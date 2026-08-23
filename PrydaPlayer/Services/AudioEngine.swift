import AVFoundation
import MediaPlayer
import Observation
import OSLog
import UIKit

/// Playback position that the renderer can extrapolate between the engine's once-a-second updates.
/// Beat-locked animation needs sub-frame accuracy, which polling `currentTime` cannot give.
struct PlaybackClock: Equatable, Sendable {
    var anchorTrackTime: TimeInterval = 0
    var anchorHostTime: TimeInterval = 0
    var isPlaying = false

    func trackTime(at hostTime: TimeInterval) -> TimeInterval {
        guard isPlaying else {
            return anchorTrackTime
        }

        return anchorTrackTime + max(0, hostTime - anchorHostTime)
    }
}

@MainActor
@Observable
final class AudioEngine {
    var isPlaying = false
    var currentTime: TimeInterval = 0
    var duration: TimeInterval = 0
    var currentFile: AudioFile?
    var errorMessage: String?
    var artworkURL: URL?
    var shuffleEnabled = false
    private(set) var playbackClock = PlaybackClock()

    private let player = AVQueuePlayer()
    private let playbackSession = PlaybackSessionStore()
    private let playbackState = PlaybackStateStore()
    let statsTracker: PlaybackStatsTracker
    private var sequenceSourceFiles: [AudioFile] = []
    private var playbackSequence: [AudioFile] = []
    private var currentSequenceIndex = 0
    private var playerItemsByID: [ObjectIdentifier: AudioFile] = [:]
    private var activeScopedURLs: Set<URL> = []
    private var timeObserverToken: Any?
    private var currentItemObservation: NSKeyValueObservation?
    private var lastSavedSecond: Int = -1
    private var restoredFileID: String?
    private var pendingLaunchRestorePosition: TimeInterval?
    private var pendingStartReason: StatsStartReason?
    private var pendingEndReason: StatsEndReason?
    private var isHandlingDeliberateTransition = false
    private var suppressSeekStat = false

    var canGoPrevious: Bool {
        !playbackSequence.isEmpty
    }

    var canGoNext: Bool {
        playbackSequence.indices.contains(currentSequenceIndex + 1)
    }

    var queueCount: Int {
        playbackSequence.count
    }

    var queuePosition: Int? {
        guard playbackSequence.indices.contains(currentSequenceIndex) else {
            return nil
        }
        return currentSequenceIndex + 1
    }

    init(statsTracker: PlaybackStatsTracker = PlaybackStatsTracker()) {
        self.statsTracker = statsTracker
        AppLogger.audio.info("Initializing audio engine")
        shuffleEnabled = playbackSession.snapshot.shuffleEnabled
        configureAudioSession()
        configureRemoteCommands()
        observePlayer()
        observeLifecycle()
    }

    func play(file: AudioFile, within folderFiles: [AudioFile], artworkURL: URL?) async {
        AppLogger.audio.info("Play requested for file: \(file.displayName, privacy: .public), folder file count: \(folderFiles.count, privacy: .public)")
        errorMessage = nil
        self.artworkURL = artworkURL

        let sequence = buildSequence(startingWith: file, from: folderFiles, shuffled: shuffleEnabled)
        guard !sequence.isEmpty else {
            errorMessage = "No playable files were found."
            AppLogger.audio.error("Play request failed because playback sequence is empty")
            return
        }

        sequenceSourceFiles = folderFiles
        playbackSequence = sequence
        currentSequenceIndex = shuffleEnabled ? 0 : (folderFiles.firstIndex(of: file) ?? 0)
        pendingStartReason = .tapped
        pendingEndReason = .selectedOther
        await playCurrentSequenceFromCurrentIndex(autoplay: true)
    }

    /// Starts a fresh shuffled queue from an arbitrary point in `files`, turning shuffle on if it was off.
    func playShuffled(from files: [AudioFile], artworkURL: URL?) async {
        guard let startingFile = files.randomElement() else {
            errorMessage = "No playable files were found."
            AppLogger.audio.error("Shuffle start requested with an empty file list")
            return
        }

        if !shuffleEnabled {
            shuffleEnabled = true
            playbackSession.saveShuffleEnabled(true)
            updateRemoteCommandAvailability()
        }

        AppLogger.audio.info("Shuffle start from: \(startingFile.displayName, privacy: .public)")
        await play(file: startingFile, within: files, artworkURL: artworkURL)
    }

    func restore(file: AudioFile, within folderFiles: [AudioFile], artworkURL: URL?, position: TimeInterval? = nil) async {
        AppLogger.audio.info("Restoring file from previous session: \(file.displayName, privacy: .public)")
        errorMessage = nil
        self.artworkURL = artworkURL
        pendingLaunchRestorePosition = position

        let sequence = buildSequence(startingWith: file, from: folderFiles, shuffled: shuffleEnabled)
        guard !sequence.isEmpty else {
            AppLogger.audio.error("Restore skipped because playback sequence is empty")
            pendingLaunchRestorePosition = nil
            return
        }

        sequenceSourceFiles = folderFiles
        playbackSequence = sequence
        currentSequenceIndex = shuffleEnabled ? 0 : (folderFiles.firstIndex(of: file) ?? 0)
        pendingStartReason = .resume
        pendingEndReason = .stopped
        await playCurrentSequenceFromCurrentIndex(autoplay: false)
    }

    func pause() {
        AppLogger.audio.info("Pausing playback")
        refreshCurrentTimeFromPlayer()
        player.pause()
        isPlaying = false
        syncPlaybackClock()
        statsTracker.setPlaying(false, position: currentTime)
        persistLaunchPlaybackPosition()
        updateNowPlayingInfo()
    }

    func resume() {
        AppLogger.audio.info("Resuming playback")
        player.play()
        isPlaying = true
        syncPlaybackClock()
        statsTracker.setPlaying(true, position: currentTime)
        updateNowPlayingInfo()
    }

    func togglePlayback() {
        isPlaying ? pause() : resume()
    }

    func goToPrevious() {
        guard !playbackSequence.isEmpty else {
            return
        }

        if currentTime > 3 || currentSequenceIndex == 0 {
            seek(to: 0)
            return
        }

        currentSequenceIndex -= 1
        pendingStartReason = .queue
        pendingEndReason = .previous
        Task {
            await playCurrentSequenceFromCurrentIndex(autoplay: true)
        }
    }

    func goToNext() {
        guard canGoNext else {
            return
        }

        currentSequenceIndex += 1
        pendingStartReason = .queue
        pendingEndReason = .next
        Task {
            await playCurrentSequenceFromCurrentIndex(autoplay: true)
        }
    }

    func setShuffleEnabled(_ enabled: Bool) {
        guard shuffleEnabled != enabled else {
            return
        }

        shuffleEnabled = enabled
        playbackSession.saveShuffleEnabled(enabled)
        rebuildSequenceAroundCurrentFile()
        updateRemoteCommandAvailability()
    }

    func seek(to seconds: TimeInterval) {
        let bounded = max(0, min(seconds, duration.isZero ? seconds : duration))
        player.seek(to: CMTime(seconds: bounded, preferredTimescale: 600))
        currentTime = bounded
        syncPlaybackClock()
        if suppressSeekStat {
            statsTracker.tick(position: bounded)
        } else {
            statsTracker.recordSeek(to: bounded)
        }
        persistLaunchPlaybackPosition()
        updateNowPlayingInfo()
    }

    func skip(seconds: TimeInterval) {
        seek(to: currentTime + seconds)
    }

    func savePlaybackSnapshot() {
        refreshCurrentTimeFromPlayer()
        persistLaunchPlaybackPosition()
        Task {
            await persistCurrentPlaybackPosition(force: true)
        }
    }

    /// The next files the queue will reach, nearest first. Analysis works ahead through this so
    /// a track's histogram is usually ready before it starts playing.
    func upcomingFiles(limit: Int) -> [AudioFile] {
        let start = currentSequenceIndex + 1
        guard start < playbackSequence.count, limit > 0 else {
            return []
        }

        return Array(playbackSequence[start..<min(start + limit, playbackSequence.count)])
    }

    private func buildSequence(startingWith selectedFile: AudioFile, from folderFiles: [AudioFile], shuffled: Bool) -> [AudioFile] {
        guard !folderFiles.isEmpty else {
            return [selectedFile]
        }

        guard let selectedIndex = folderFiles.firstIndex(of: selectedFile) else {
            return [selectedFile]
        }

        if !shuffled {
            return folderFiles
        }

        var remainingFiles = folderFiles
        remainingFiles.remove(at: selectedIndex)
        remainingFiles.shuffle()
        return [selectedFile] + remainingFiles
    }

    private func rebuildSequenceAroundCurrentFile() {
        guard let currentFile else {
            return
        }

        guard !sequenceSourceFiles.isEmpty else {
            playbackSequence = [currentFile]
            currentSequenceIndex = 0
            return
        }

        playbackSequence = buildSequence(
            startingWith: currentFile,
            from: sequenceSourceFiles,
            shuffled: shuffleEnabled
        )
        currentSequenceIndex = playbackSequence.firstIndex(of: currentFile) ?? 0
    }

    private func playCurrentSequenceFromCurrentIndex(autoplay: Bool) async {
        guard playbackSequence.indices.contains(currentSequenceIndex) else {
            AppLogger.audio.error("Playback sequence index out of bounds: \(self.currentSequenceIndex, privacy: .public)")
            return
        }

        let upcomingFiles = Array(playbackSequence[currentSequenceIndex...])
        let file = playbackSequence[currentSequenceIndex]

        isHandlingDeliberateTransition = true
        if statsTracker.hasCurrentAttempt {
            let endReason = pendingEndReason ?? .stopped
            statsTracker.endAttempt(reason: endReason, finalPosition: currentTime)
        }

        player.pause()
        player.removeAllItems()
        releaseScopedURLs()
        playerItemsByID.removeAll()
        currentFile = file
        currentTime = 0
        duration = file.duration ?? 0
        lastSavedSecond = -1
        restoredFileID = nil
        playbackSession.saveCurrentFileID(file.id)
        playbackSession.saveCurrentPlaybackPosition(0)

        let startReason = pendingStartReason ?? .autoplay
        statsTracker.startAttempt(
            file: file,
            reason: startReason,
            source: file.parentFolder,
            position: pendingLaunchRestorePosition ?? 0,
            isPlaying: autoplay
        )
        pendingStartReason = nil
        pendingEndReason = nil

        for (index, audioFile) in upcomingFiles.enumerated() {
            let didStartAccessing = audioFile.url.startAccessingSecurityScopedResource()
            AppLogger.audio.debug("Queueing file: \(audioFile.displayName, privacy: .public), started access: \(didStartAccessing, privacy: .public)")
            activeScopedURLs.insert(audioFile.url)

            if index < 2 {
                try? requestDownloadIfNeeded(for: audioFile.url)
            }

            let item = AVPlayerItem(url: audioFile.url)
            player.insert(item, after: nil)
            playerItemsByID[ObjectIdentifier(item)] = audioFile
        }

        let deferredDownloadURLs = upcomingFiles.dropFirst(2).map(\.url)
        if !deferredDownloadURLs.isEmpty {
            Task.detached(priority: .utility) {
                for url in deferredDownloadURLs {
                    try? Self.requestDownloadIfNeededInBackground(for: url)
                }
            }
        }

        if autoplay {
            player.play()
            isPlaying = true
            AppLogger.audio.info("Playback started")
        } else {
            player.pause()
            isPlaying = false
            AppLogger.audio.info("Playback queue restored paused")
        }
        isHandlingDeliberateTransition = false
        syncPlaybackClock()
        updateCurrentItemState()
        updateNowPlayingInfo()
    }

    private func configureAudioSession() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playback, mode: .default, policy: .longFormAudio)
            try audioSession.setActive(true)
            AppLogger.audio.info("Audio session configured for playback")
        } catch {
            errorMessage = error.localizedDescription
            AppLogger.audio.error("Audio session configuration failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func configureRemoteCommands() {
        let commandCenter = MPRemoteCommandCenter.shared()
        commandCenter.playCommand.isEnabled = true
        commandCenter.pauseCommand.isEnabled = true
        commandCenter.togglePlayPauseCommand.isEnabled = true
        commandCenter.changePlaybackPositionCommand.isEnabled = true
        commandCenter.skipForwardCommand.isEnabled = true
        commandCenter.skipBackwardCommand.isEnabled = true
        commandCenter.nextTrackCommand.isEnabled = true
        commandCenter.previousTrackCommand.isEnabled = true
        commandCenter.skipForwardCommand.preferredIntervals = [15]
        commandCenter.skipBackwardCommand.preferredIntervals = [15]

        commandCenter.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }

        commandCenter.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }

        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayback() }
            return .success
        }

        commandCenter.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skip(seconds: 15) }
            return .success
        }

        commandCenter.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skip(seconds: -15) }
            return .success
        }

        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.goToNext() }
            return .success
        }

        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.goToPrevious() }
            return .success
        }

        commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }

            Task { @MainActor in self?.seek(to: event.positionTime) }
            return .success
        }
    }

    private func observePlayer() {
        currentItemObservation = player.observe(\.currentItem, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor in
                self?.updateCurrentItemState()
            }
        }

        timeObserverToken = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 1, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor in
                guard let self else {
                    return
                }

                self.currentTime = time.seconds.isFinite ? time.seconds : 0
                self.duration = self.player.currentItem?.duration.seconds.isFinite == true
                    ? self.player.currentItem?.duration.seconds ?? 0
                    : (self.currentFile?.duration ?? 0)
                self.isPlaying = self.player.timeControlStatus == .playing
                self.syncPlaybackClock()
                self.statsTracker.setPlaying(self.isPlaying, position: self.currentTime)
                self.persistLaunchPlaybackPosition()
                self.updateNowPlayingInfo()
                await self.persistCurrentPlaybackPosition(force: false)
            }
        }
    }

    private func observeLifecycle() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAudioInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance()
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(savePlaybackOnLifecycleEvent),
            name: UIApplication.willResignActiveNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(savePlaybackOnLifecycleEvent),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
    }

    @objc
    private func handleAudioInterruption(_ notification: Notification) {
        guard
            let info = notification.userInfo,
            let rawType = info[AVAudioSessionInterruptionTypeKey] as? UInt,
            let interruptionType = AVAudioSession.InterruptionType(rawValue: rawType)
        else {
            return
        }

        if interruptionType == .began {
            AppLogger.audio.info("Audio interruption began")
            pause()
            return
        }

        if interruptionType == .ended,
           let optionsValue = info[AVAudioSessionInterruptionOptionKey] as? UInt,
           AVAudioSession.InterruptionOptions(rawValue: optionsValue).contains(.shouldResume) {
            AppLogger.audio.info("Audio interruption ended with resume option")
            resume()
        }
    }

    @objc
    private func savePlaybackOnLifecycleEvent() {
        savePlaybackSnapshot()
    }

    private func updateCurrentItemState() {
        guard let item = player.currentItem else {
            isPlaying = false
            currentFile = nil
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }

        let identifier = ObjectIdentifier(item)
        if let file = playerItemsByID[identifier] {
            currentFile = file
            playbackSession.saveCurrentFileID(file.id)
            if let sequenceIndex = playbackSequence.firstIndex(of: file) {
                currentSequenceIndex = sequenceIndex
            }
            duration = item.duration.seconds.isFinite ? item.duration.seconds : (file.duration ?? 0)
            AppLogger.audio.info("Current queue item changed to: \(file.displayName, privacy: .public)")

            if !isHandlingDeliberateTransition,
               statsTracker.currentTrackPath != file.relativePath {
                if statsTracker.hasCurrentAttempt {
                    statsTracker.endAttempt(reason: .completed, finalPosition: statsTracker.currentLastPosition)
                }
                statsTracker.startAttempt(
                    file: file,
                    reason: .autoplay,
                    source: file.parentFolder,
                    position: 0,
                    isPlaying: player.timeControlStatus == .playing
                )
            }

            restorePositionIfNeededForCurrentItem(file)
        }

        isPlaying = player.timeControlStatus == .playing
        updateRemoteCommandAvailability()
        updateNowPlayingInfo()
    }

    private func updateRemoteCommandAvailability() {
        let isMix = currentFile?.isMix == true
        let commandCenter = MPRemoteCommandCenter.shared()
        commandCenter.skipForwardCommand.isEnabled = isMix
        commandCenter.skipBackwardCommand.isEnabled = isMix
        commandCenter.changePlaybackPositionCommand.isEnabled = currentFile != nil
        commandCenter.nextTrackCommand.isEnabled = canGoNext
        commandCenter.previousTrackCommand.isEnabled = canGoPrevious
    }

    private func updateNowPlayingInfo() {
        guard let currentFile else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }

        var nowPlayingInfo: [String: Any] = [
            MPMediaItemPropertyTitle: currentFile.titleName,
            MPMediaItemPropertyArtist: currentFile.displayArtistEventName,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]

        if duration > 0 {
            nowPlayingInfo[MPMediaItemPropertyPlaybackDuration] = duration
        }

        if let artworkURL,
           let image = UIImage(contentsOfFile: artworkURL.path) {
            nowPlayingInfo[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = nowPlayingInfo
    }

    private func syncPlaybackClock() {
        // `currentTime` is the position the player has decoded to, not what is coming out of the
        // speaker — the output buffer runs ahead. Beat-locked visuals have to follow what is
        // heard, so back the anchor off by the session's reported output latency.
        let outputLatency = AVAudioSession.sharedInstance().outputLatency
        playbackClock = PlaybackClock(
            anchorTrackTime: max(currentTime - outputLatency, 0),
            anchorHostTime: Date.timeIntervalSinceReferenceDate,
            isPlaying: isPlaying
        )
    }

    private func refreshCurrentTimeFromPlayer() {
        let playerTime = player.currentTime().seconds
        guard playerTime.isFinite, playerTime >= 0 else {
            return
        }

        currentTime = playerTime
    }

    private func persistLaunchPlaybackPosition() {
        guard currentFile != nil else {
            return
        }

        playbackSession.saveCurrentPlaybackPosition(currentTime)
    }

    private func restorePositionIfNeeded(for file: AudioFile) async {
        suppressSeekStat = true
        defer { suppressSeekStat = false }

        if let pendingLaunchRestorePosition {
            self.pendingLaunchRestorePosition = nil
            guard pendingLaunchRestorePosition > 0 else {
                AppLogger.audio.debug("Launch restore position is zero; no seek needed")
                return
            }

            AppLogger.audio.info("Restoring launch playback position for \(file.displayName, privacy: .public) to \(Int(pendingLaunchRestorePosition), privacy: .public)s")
            seek(to: pendingLaunchRestorePosition)
            return
        }

        guard file.isMix else {
            AppLogger.audio.debug("Track is not a mix; no resume seek")
            return
        }

        let savedPosition = await playbackState.position(for: file)
        guard savedPosition > 0 else {
            AppLogger.audio.debug("No saved resume position for mix: \(file.displayName, privacy: .public)")
            return
        }

        let playerPosition = player.currentTime().seconds
        AppLogger.audio.info("Restoring mix position for \(file.displayName, privacy: .public) to \(Int(savedPosition), privacy: .public)s (player was at \(playerPosition.isFinite ? Int(playerPosition) : -1, privacy: .public)s)")
        seek(to: savedPosition)
    }

    private func restorePositionIfNeededForCurrentItem(_ file: AudioFile) {
        guard restoredFileID != file.id else {
            return
        }

        restoredFileID = file.id
        lastSavedSecond = -1

        Task {
            await restorePositionIfNeeded(for: file)
        }
    }

    private func persistCurrentPlaybackPosition(force: Bool) async {
        guard let currentFile else {
            return
        }

        guard currentFile.isMix else {
            return
        }

        let roundedSecond = Int(currentTime.rounded(.down))
        guard force || roundedSecond / 10 != lastSavedSecond / 10 else {
            return
        }

        lastSavedSecond = roundedSecond
        await playbackState.save(position: currentTime, for: currentFile)
    }

    private func requestDownloadIfNeeded(for url: URL) throws {
        try Self.requestDownloadIfNeededInBackground(for: url)
    }

    nonisolated static func requestDownloadIfNeededInBackground(for url: URL) throws {
        let keys: Set<URLResourceKey> = [
            .isUbiquitousItemKey,
            .ubiquitousItemDownloadingStatusKey
        ]
        let values = try url.resourceValues(forKeys: keys)
        guard values.isUbiquitousItem == true else {
            return
        }

        if values.ubiquitousItemDownloadingStatus != .current {
            AppLogger.audio.info("Requesting iCloud download for playback: \(url.lastPathComponent, privacy: .public)")
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        }
    }

    private func releaseScopedURLs() {
        AppLogger.audio.debug("Releasing security-scoped URLs: \(self.activeScopedURLs.count, privacy: .public)")
        for url in activeScopedURLs {
            url.stopAccessingSecurityScopedResource()
        }
        activeScopedURLs.removeAll()
    }
}
