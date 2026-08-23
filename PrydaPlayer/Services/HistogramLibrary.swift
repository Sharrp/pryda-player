import Foundation
import Observation
import UIKit

/// Schedules track analysis and publishes what the UI needs to know about it.
///
/// Three things shape the schedule:
/// - **Priority.** The playing track first, then the tracks the queue is about to reach, then
///   whatever is on screen, then the rest of the library.
/// - **Concurrency.** Several decodes run at once. One at a time meant a library rebuild took
///   hours; the limit drops while music plays so playback keeps its cores.
/// - **Playback is not a reason to stop.** Indexing used to pause the moment music started, which
///   is precisely when the phone is locked and the app has unlimited background time. It now runs
///   through playback, and holds a background-task assertion so a run survives the app being
///   backgrounded while paused.
@MainActor
@Observable
final class HistogramLibrary {
    enum CurrentTrackState: Equatable {
        case idle
        case loading
        case ready(TrackHistogram)
        case unavailable
    }

    private enum JobPriority: Int, Comparable {
        case currentTrack = 0
        /// The next few tracks the playback queue will reach.
        case upNext = 1
        /// On screen in the library list.
        case nearby = 2
        case libraryIndex = 3

        static func < (lhs: JobPriority, rhs: JobPriority) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    private struct Job: Equatable {
        let file: AudioFile
        let priority: JobPriority
    }

    private struct ActiveJob {
        let priority: JobPriority
        let task: Task<Void, Never>
    }

    private enum EntryState: Equatable {
        case queued
        case loading
        case ready(TrackHistogram)
        case failed(Date)
        /// An iCloud placeholder. A download was asked for; retry once it lands.
        case awaitingDownload(Date)
    }

    /// What the seek band shows while analysis runs.
    ///
    /// One indicator covers the whole run. It reports beat detection first, because that is what
    /// the sphere needs and what finishes first, then switches to the histogram count.
    struct IndexProgress: Equatable {
        enum Phase: Equatable {
            case idle
            case detectingBeats
            case buildingHistograms
        }

        var phase: Phase = .idle
        /// Tracks whose analysis is done.
        var completed = 0
        /// Tracks the run knows about at all.
        var total = 0
        /// Still queued or in flight.
        var remaining = 0
        /// How many of those are decoding right now.
        var running = 0
        /// Decode progress of the job worth watching, or nil when it cannot be estimated.
        var currentFraction: Double?

        var hasWork: Bool {
            remaining > 0
        }
    }

    var currentTrackState: CurrentTrackState = .idle
    private(set) var indexProgress = IndexProgress()
    /// Beat grid for the track playing now, once analysis has produced one.
    private(set) var currentBeatMap: TrackBeatMap?

    /// True while the playing track has no beat grid yet but work for it is in flight or queued.
    var isAnalysingCurrentTrack: Bool {
        guard let currentFile, currentBeatMap == nil else {
            return false
        }

        return activeJobs[currentFile.id] != nil || queue.contains { $0.file.id == currentFile.id }
    }

    /// How far ahead of the playhead to work. Three tracks is roughly fifteen minutes of music —
    /// long enough that a decode finishes before the queue arrives, short enough that a skip
    /// does not waste much.
    static let lookahead = 3

    private var beatMaps: [String: TrackBeatMap] = [:]
    private var mediaRootURL: URL?
    private var currentFile: AudioFile?
    private var isPlaybackActive = false
    private var queue: [Job] = []
    private var activeJobs: [String: ActiveJob] = [:]
    private var activeFractions: [String: Double] = [:]
    private var entryStates: [String: EntryState] = [:]
    private var libraryFiles: [AudioFile] = []
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    private var retrySweep: Task<Void, Never>?
    private var isBatching = false

    /// Decodes are CPU-bound and the audio graph needs headroom, so the cap tightens during
    /// playback rather than dropping to zero the way it used to.
    private var concurrencyLimit: Int {
        let cores = ProcessInfo.processInfo.activeProcessorCount
        return isPlaybackActive
            ? max(1, min(2, cores - 2))
            : max(2, min(4, cores - 1))
    }

    private var worker: TrackAnalysisWorker? {
        mediaRootURL.map { TrackAnalysisWorker(cache: AnalysisCache(mediaRootURL: $0)) }
    }

    // MARK: - Lifecycle

    func setMediaRoot(_ url: URL?) async {
        let rootChanged = mediaRootURL != url
        mediaRootURL = url

        guard let url else {
            reset(clearCurrentTrack: true)
            return
        }

        let invalidated = await Task.detached(priority: .utility) {
            do {
                return try AnalysisCache.prepare(mediaRootURL: url)
            } catch {
                AppLogger.histogram.error("Histogram cache setup failed for \(url.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
                return false
            }
        }.value

        guard rootChanged || invalidated else {
            return
        }

        reset(clearCurrentTrack: rootChanged)
    }

    private func reset(clearCurrentTrack: Bool) {
        for active in activeJobs.values {
            active.task.cancel()
        }
        activeJobs.removeAll()
        activeFractions.removeAll()
        queue.removeAll()
        entryStates.removeAll()
        beatMaps.removeAll()
        currentBeatMap = nil
        indexProgress = IndexProgress()
        endBackgroundAssertion()

        if clearCurrentTrack {
            currentFile = nil
            libraryFiles = []
            currentTrackState = .idle
        } else {
            currentTrackState = currentFile == nil ? .idle : .loading
        }
    }

    func setPlaybackActive(_ active: Bool) {
        guard isPlaybackActive != active else {
            return
        }

        isPlaybackActive = active
        startJobsIfNeeded()
    }

    // MARK: - Scheduling

    func prepareCurrentTrack(_ file: AudioFile?) {
        currentFile = file

        guard let file else {
            currentTrackState = .idle
            currentBeatMap = nil
            refreshProgress()
            return
        }

        currentBeatMap = beatMaps[file.id]

        if case .ready(let histogram)? = entryStates[file.id] {
            currentTrackState = .ready(histogram)
            refreshProgress()
            return
        }

        if case .failed(let failedAt)? = entryStates[file.id], failedAt.addingTimeInterval(45) > Date() {
            currentTrackState = .unavailable
            refreshProgress()
            return
        }

        currentTrackState = .loading
        enqueue(file, priority: .currentTrack)
        refreshProgress()
    }

    /// Works ahead on the tracks the playback queue will reach next.
    func prepareUpcoming(_ files: [AudioFile]) {
        for file in files.prefix(Self.lookahead) {
            enqueue(file, priority: .upNext)
        }
    }

    func preheatVisibleTrack(_ file: AudioFile) {
        guard mediaRootURL != nil, entryStates[file.id] == nil else {
            return
        }

        enqueue(file, priority: .nearby)
    }

    func queueLibraryIndexing(_ files: [AudioFile]) {
        libraryFiles = files

        // Enqueue the whole library as one batch: starting jobs and republishing progress per
        // file would push several hundred observable updates through SwiftUI for one scan.
        isBatching = true
        for file in files where entryStates[file.id] == nil {
            enqueue(file, priority: .libraryIndex)
        }
        isBatching = false

        startJobsIfNeeded()
    }

    private func enqueue(_ file: AudioFile, priority: JobPriority) {
        guard mediaRootURL != nil else {
            return
        }

        switch entryStates[file.id] {
        case .ready, .loading:
            return
        case .failed(let failedAt) where failedAt.addingTimeInterval(45) > Date():
            return
        case .awaitingDownload(let deferredAt) where deferredAt.addingTimeInterval(30) > Date():
            return
        default:
            break
        }

        // `.queued` is the only state that means "already in the queue", so a file being seen for
        // the first time never has to scan it. That keeps a full-library enqueue linear.
        if case .queued = entryStates[file.id] {
            guard
                let existingIndex = queue.firstIndex(where: { $0.file.id == file.id }),
                queue[existingIndex].priority > priority
            else {
                return
            }
            queue.remove(at: existingIndex)
        }

        let job = Job(file: file, priority: priority)
        if let last = queue.last, last.priority <= priority {
            // The common case, and the whole of a library batch: nothing to jump ahead of.
            queue.append(job)
        } else {
            queue.insert(job, at: queue.firstIndex { $0.priority > priority } ?? queue.endIndex)
        }
        entryStates[file.id] = .queued

        guard !isBatching else {
            return
        }

        preemptLowerPriorityJob(than: priority)
        startJobsIfNeeded()
    }

    /// Every slot can already be busy with library indexing when the listener opens a track. Rather
    /// than making them wait out a whole decode, the least urgent job steps aside and is requeued.
    ///
    /// Only the playing track preempts. Letting the lookahead do it too would cancel and restart
    /// work every time the queue advances, for no gain — those tracks are minutes away.
    private func preemptLowerPriorityJob(than priority: JobPriority) {
        guard priority == .currentTrack, activeJobs.count >= concurrencyLimit else {
            return
        }

        guard
            let victim = activeJobs
                .filter({ $0.value.priority > priority })
                .max(by: { $0.value.priority < $1.value.priority })
        else {
            return
        }

        victim.value.task.cancel()
    }

    private func startJobsIfNeeded() {
        guard let worker else {
            return
        }

        while activeJobs.count < concurrencyLimit, !queue.isEmpty {
            start(job: queue.removeFirst(), using: worker)
        }

        if activeJobs.isEmpty {
            endBackgroundAssertion()
        } else {
            beginBackgroundAssertion()
        }

        scheduleRetrySweepIfNeeded()
        refreshProgress()
    }

    private func start(job: Job, using worker: TrackAnalysisWorker) {
        let fileID = job.file.id
        entryStates[fileID] = .loading

        if currentFile?.id == fileID {
            currentTrackState = .loading
        }

        // The beat grid can be derived from the opening minutes, so publish it as soon as enough
        // audio has been read instead of making the listener wait for the whole file to decode.
        let onPartialBeatMap: @Sendable (TrackBeatMap) -> Void = { [weak self] beatMap in
            Task { @MainActor in
                guard let self, self.currentFile?.id == fileID, self.currentBeatMap == nil else {
                    return
                }
                self.currentBeatMap = beatMap
                self.refreshProgress()
            }
        }

        let onProgress: @Sendable (Double) -> Void = { [weak self] fraction in
            Task { @MainActor in
                guard let self, self.activeJobs[fileID] != nil else {
                    return
                }

                // Several decodes report at once; only republish on a visible move.
                guard abs((self.activeFractions[fileID] ?? 0) - fraction) >= 0.01 else {
                    self.activeFractions[fileID] = fraction
                    return
                }

                self.activeFractions[fileID] = fraction
                self.refreshProgress()
            }
        }

        let task = Task(priority: .utility) { [weak self] in
            do {
                let outcome = try await worker.analyse(
                    file: job.file,
                    onProgress: onProgress,
                    onPartialBeatMap: job.priority == .currentTrack ? onPartialBeatMap : nil
                )
                await MainActor.run {
                    self?.finish(job: job, outcome: .success(outcome))
                }
            } catch is CancellationError {
                await MainActor.run {
                    self?.requeue(job)
                }
            } catch {
                await MainActor.run {
                    self?.finish(job: job, outcome: .failure(error))
                }
            }
        }

        activeJobs[fileID] = ActiveJob(priority: job.priority, task: task)
    }

    private func finish(job: Job, outcome: Result<TrackAnalysisWorker.Outcome, Error>) {
        let fileID = job.file.id
        activeJobs.removeValue(forKey: fileID)
        activeFractions.removeValue(forKey: fileID)

        switch outcome {
        case .success(.analysed(let analysis)):
            entryStates[fileID] = .ready(analysis.histogram)
            if let beatMap = analysis.beatMap {
                beatMaps[fileID] = beatMap
            }
            if currentFile?.id == fileID {
                currentTrackState = .ready(analysis.histogram)
                currentBeatMap = analysis.beatMap ?? currentBeatMap
            }

        case .success(.notLocalYet):
            entryStates[fileID] = .awaitingDownload(Date())
            if currentFile?.id == fileID {
                currentTrackState = .loading
            }

        case .failure(let error):
            entryStates[fileID] = .failed(Date())
            AppLogger.histogram.error("Histogram generation failed for \(job.file.relativePath, privacy: .public): \(error.localizedDescription, privacy: .public)")
            if currentFile?.id == fileID {
                currentTrackState = .unavailable
            }
        }

        startJobsIfNeeded()
    }

    private func requeue(_ job: Job) {
        activeJobs.removeValue(forKey: job.file.id)
        activeFractions.removeValue(forKey: job.file.id)
        entryStates.removeValue(forKey: job.file.id)
        enqueue(job.file, priority: job.priority)
        startJobsIfNeeded()
    }

    // MARK: - Deferred files

    /// Tracks that were still iCloud placeholders get a download request and a later retry.
    /// Without this a freshly added track never indexes until the library is pulled to refresh.
    private func scheduleRetrySweepIfNeeded() {
        let hasDeferred = entryStates.values.contains { state in
            if case .awaitingDownload = state {
                return true
            }
            return false
        }

        guard hasDeferred else {
            retrySweep?.cancel()
            retrySweep = nil
            return
        }

        guard retrySweep == nil else {
            return
        }

        retrySweep = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard let self, !Task.isCancelled else {
                    return
                }

                let deferred = self.entryStates.compactMap { id, state -> String? in
                    if case .awaitingDownload = state {
                        return id
                    }
                    return nil
                }

                guard !deferred.isEmpty else {
                    self.retrySweep = nil
                    return
                }

                for id in deferred {
                    self.entryStates.removeValue(forKey: id)
                }

                if let currentFile = self.currentFile, deferred.contains(currentFile.id) {
                    self.enqueue(currentFile, priority: .currentTrack)
                }

                for file in self.libraryFiles where deferred.contains(file.id) {
                    self.enqueue(file, priority: .libraryIndex)
                }
            }
        }
    }

    // MARK: - Progress

    private func refreshProgress() {
        var ready = 0
        var pending = 0
        for state in entryStates.values {
            switch state {
            case .ready:
                ready += 1
            case .queued, .loading, .awaitingDownload:
                pending += 1
            case .failed:
                break
            }
        }

        var progress = IndexProgress()
        progress.total = max(max(libraryFiles.count, entryStates.count), ready + pending)
        progress.completed = ready
        progress.remaining = pending
        progress.running = activeJobs.count
        progress.currentFraction = watchedFraction()
        progress.phase = phase(remaining: pending)
        indexProgress = progress
    }

    /// The playing track's decode when there is one, otherwise the job furthest along, so the bar
    /// keeps moving during background indexing instead of sitting still.
    private func watchedFraction() -> Double? {
        if let currentFile, let fraction = activeFractions[currentFile.id] {
            return fraction
        }

        return activeFractions.values.max()
    }

    private func phase(remaining: Int) -> IndexProgress.Phase {
        if isAnalysingCurrentTrack {
            return .detectingBeats
        }

        return remaining > 0 ? .buildingHistograms : .idle
    }

    // MARK: - Background assertion

    private func beginBackgroundAssertion() {
        guard backgroundTaskID == .invalid else {
            return
        }

        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "TrackAnalysis") { [weak self] in
            self?.endBackgroundAssertion()
        }
    }

    private func endBackgroundAssertion() {
        guard backgroundTaskID != .invalid else {
            return
        }

        UIApplication.shared.endBackgroundTask(backgroundTaskID)
        backgroundTaskID = .invalid
    }
}
