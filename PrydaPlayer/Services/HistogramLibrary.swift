import AVFoundation
import CoreMedia
import CryptoKit
import Foundation
import Observation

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
        case nearby = 1
        case libraryIndex = 2

        static func < (lhs: JobPriority, rhs: JobPriority) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    private struct Job: Equatable {
        let file: AudioFile
        let priority: JobPriority
    }

    private enum EntryState: Equatable {
        case queued
        case loading
        case ready(TrackHistogram)
        case failed(Date)
    }

    /// Snapshot of the background indexing run, used by the seek band while a histogram is still being built.
    struct IndexProgress: Equatable {
        var completed: Int = 0
        var total: Int = 0
        /// Decode progress of the job running right now, or `nil` when it cannot be estimated.
        var currentFraction: Double?

        /// 1-based position of the job currently being built.
        var currentPosition: Int {
            guard total > 0 else { return 0 }
            return min(completed + 1, total)
        }

        var hasWork: Bool {
            total > 0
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

        return activeJob?.file.id == currentFile.id || queue.contains { $0.file.id == currentFile.id }
    }
    private var beatMaps: [String: TrackBeatMap] = [:]

    private let worker = HistogramWorker()
    private var mediaRootURL: URL?
    private var currentFile: AudioFile?
    private var isPlaybackActive = false
    private var activeJob: Job?
    private var activeTask: Task<Void, Never>?
    private var queue: [Job] = []
    private var entryStates: [String: EntryState] = [:]

    func setMediaRoot(_ url: URL?) async {
        let rootChanged = mediaRootURL != url

        if rootChanged {
            mediaRootURL = url
            currentFile = nil
            currentTrackState = .idle
            queue.removeAll()
            entryStates.removeAll()
            beatMaps.removeAll()
            currentBeatMap = nil
            indexProgress = IndexProgress()
            activeTask?.cancel()
            activeTask = nil
            activeJob = nil
        }

        guard let url else {
            mediaRootURL = nil
            return
        }

        do {
            let invalidated = try await worker.prepareCacheDirectory(for: url)
            guard invalidated else {
                return
            }

            queue.removeAll()
            entryStates.removeAll()
            beatMaps.removeAll()
            currentBeatMap = nil
            indexProgress = IndexProgress()
            activeTask?.cancel()
            activeTask = nil
            activeJob = nil

            if currentFile == nil {
                currentTrackState = .idle
            } else {
                currentTrackState = .loading
            }
        } catch {
            AppLogger.histogram.error("Histogram cache setup failed for \(url.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    func setPlaybackActive(_ active: Bool) {
        isPlaybackActive = active

        if active, activeJob?.priority != .currentTrack {
            activeTask?.cancel()
        }

        startNextJobIfNeeded()
    }

    func prepareCurrentTrack(_ file: AudioFile?) {
        currentFile = file

        guard let file else {
            currentTrackState = .idle
            currentBeatMap = nil
            return
        }

        currentBeatMap = beatMaps[file.id]

        if case .ready(let histogram)? = entryStates[file.id] {
            currentTrackState = .ready(histogram)
            return
        }

        if case .failed(let failedAt)? = entryStates[file.id],
           failedAt.addingTimeInterval(45) > Date() {
            currentTrackState = .unavailable
            return
        }

        currentTrackState = .loading
        enqueue(file, priority: .currentTrack)
    }

    func preheatVisibleTrack(_ file: AudioFile) {
        guard mediaRootURL != nil else {
            return
        }

        guard entryStates[file.id] == nil else {
            return
        }

        enqueue(file, priority: .nearby)
    }

    func queueLibraryIndexing(_ files: [AudioFile]) {
        indexProgress.total = max(files.count, entryStates.count)
        refreshCompletedCount()

        guard !isPlaybackActive else {
            return
        }

        for file in files {
            guard entryStates[file.id] == nil else {
                continue
            }

            enqueue(file, priority: .libraryIndex)
        }
    }

    private func enqueue(_ file: AudioFile, priority: JobPriority) {
        if let activeJob, activeJob.file.id == file.id {
            if priority == .currentTrack, activeJob.priority != .currentTrack {
                activeTask?.cancel()
            }
            return
        }

        if let existingIndex = queue.firstIndex(where: { $0.file.id == file.id }) {
            let existing = queue[existingIndex]
            if existing.priority <= priority {
                return
            }
            queue.remove(at: existingIndex)
        }

        let job = Job(file: file, priority: priority)
        let insertionIndex = queue.firstIndex { $0.priority > priority } ?? queue.endIndex
        queue.insert(job, at: insertionIndex)

        if entryStates[file.id] == nil {
            entryStates[file.id] = .queued
        }

        startNextJobIfNeeded()
    }

    private func startNextJobIfNeeded() {
        guard activeTask == nil, let mediaRootURL else {
            return
        }

        guard let nextIndex = queue.firstIndex(where: { !isPlaybackActive || $0.priority == .currentTrack }) else {
            return
        }

        let job = queue.remove(at: nextIndex)
        activeJob = job
        entryStates[job.file.id] = .loading
        indexProgress.currentFraction = nil

        if currentFile?.id == job.file.id {
            currentTrackState = .loading
        }

        // The beat grid can be derived from the opening minutes, so publish it as soon as enough
        // audio has been read instead of making the listener wait for the whole file to decode.
        let onPartialBeatMap: @Sendable (TrackBeatMap) -> Void = { beatMap in
            Task { @MainActor in
                guard self.currentFile?.id == job.file.id, self.currentBeatMap == nil else {
                    return
                }
                self.currentBeatMap = beatMap
            }
        }

        let onProgress: @Sendable (Double) -> Void = { fraction in
            Task { @MainActor in
                guard self.activeJob?.file.id == job.file.id else {
                    return
                }
                self.indexProgress.currentFraction = fraction
            }
        }

        activeTask = Task(priority: .utility) { [worker] in
            do {
                guard try await worker.shouldGenerateHistogram(for: job.file.url) else {
                    await MainActor.run {
                        self.defer(job: job)
                    }
                    return
                }

                let analysis = try await worker.loadOrGenerateAnalysis(
                    for: job.file,
                    mediaRootURL: mediaRootURL,
                    onProgress: onProgress,
                    onPartialBeatMap: job.priority == .currentTrack ? onPartialBeatMap : nil
                )

                await MainActor.run {
                    self.finish(job: job, result: .success(analysis))
                }
            } catch is CancellationError {
                await MainActor.run {
                    self.requeueIfNeeded(job)
                }
            } catch {
                await MainActor.run {
                    self.finish(job: job, result: .failure(error))
                }
            }
        }
    }

    private func finish(job: Job, result: Result<TrackAnalysis, Error>) {
        activeTask = nil
        activeJob = nil
        indexProgress.currentFraction = nil

        switch result {
        case .success(let analysis):
            entryStates[job.file.id] = .ready(analysis.histogram)
            beatMaps[job.file.id] = analysis.beatMap
            if currentFile?.id == job.file.id {
                currentTrackState = .ready(analysis.histogram)
                currentBeatMap = analysis.beatMap
            }
        case .failure(let error):
            entryStates[job.file.id] = .failed(Date())
            AppLogger.histogram.error("Histogram generation failed for \(job.file.relativePath, privacy: .public): \(error.localizedDescription, privacy: .public)")
            if currentFile?.id == job.file.id {
                currentTrackState = .unavailable
            }
        }

        refreshCompletedCount()
        startNextJobIfNeeded()
    }

    private func refreshCompletedCount() {
        let ready = entryStates.values.filter { state in
            if case .ready = state {
                return true
            }
            return false
        }.count

        indexProgress.total = max(indexProgress.total, ready)
        indexProgress.completed = ready
    }

    private func `defer`(job: Job) {
        activeTask = nil
        activeJob = nil

        if job.priority == .currentTrack {
            currentTrackState = .loading
            entryStates[job.file.id] = .queued

            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                guard self.currentFile?.id == job.file.id else {
                    return
                }
                self.enqueue(job.file, priority: .currentTrack)
            }
        } else {
            entryStates.removeValue(forKey: job.file.id)
        }

        startNextJobIfNeeded()
    }

    private func requeueIfNeeded(_ job: Job) {
        activeTask = nil
        activeJob = nil

        if job.priority == .currentTrack {
            enqueue(job.file, priority: .currentTrack)
        } else {
            entryStates.removeValue(forKey: job.file.id)
            queue.insert(job, at: queue.endIndex)
        }

        startNextJobIfNeeded()
    }
}

/// One decode pass yields both artifacts. They are cached separately so a change to one
/// analysis does not throw away the other.
struct TrackAnalysis: Sendable {
    let histogram: TrackHistogram
    let beatMap: TrackBeatMap?
}

private actor HistogramWorker {
    private static let cacheSchemaVersion = TrackHistogram.version
    private static let versionFileName = "cache-version.json"
    private static let beatSchemaVersion = TrackBeatMap.version

    private struct BeatCacheRecord: Codable {
        let sourceFileSize: Int64?
        let sourceModificationTime: TimeInterval?
        /// Nil means "analysed, no usable beat" — cached so the decode is not repeated forever.
        let beatMap: TrackBeatMap?
    }

    enum WorkerError: LocalizedError {
        case audioTrackMissing
        case assetReadFailed(String)
        case notAvailableLocally

        var errorDescription: String? {
            switch self {
            case .audioTrackMissing:
                return "No audio track found."
            case .assetReadFailed(let message):
                return message
            case .notAvailableLocally:
                return "Histogram source file is not local yet."
            }
        }
    }

    private struct CacheMetadata: Codable {
        let checksum: String
        let cacheFileName: String
        let sourceFileSize: Int64?
        let sourceModificationTime: TimeInterval?
    }

    private struct CacheVersion: Codable {
        let schemaVersion: Int
    }

    func prepareCacheDirectory(for mediaRootURL: URL) throws -> Bool {
        let directory = mediaRootURL
            .appending(path: ".app", directoryHint: .isDirectory)
            .appending(path: "histograms", directoryHint: .isDirectory)

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return try ensureCacheVersion(in: directory)
    }

    func shouldGenerateHistogram(for url: URL) async throws -> Bool {
        let values = try url.resourceValues(forKeys: [
            .isUbiquitousItemKey,
            .ubiquitousItemDownloadingStatusKey
        ])

        guard values.isUbiquitousItem == true else {
            return true
        }

        return values.ubiquitousItemDownloadingStatus == .current
    }

    func loadOrGenerateAnalysis(
        for file: AudioFile,
        mediaRootURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void,
        onPartialBeatMap: (@Sendable (TrackBeatMap) -> Void)? = nil
    ) async throws -> TrackAnalysis {
        let cachedHistogram = try loadCachedHistogram(for: file, mediaRootURL: mediaRootURL)
        let cachedBeats = try loadCachedBeatRecord(for: file, mediaRootURL: mediaRootURL)

        if let cachedHistogram, let cachedBeats {
            return TrackAnalysis(histogram: cachedHistogram, beatMap: cachedBeats.beatMap)
        }

        let decoded = try await decodeTrack(
            for: file,
            onProgress: onProgress,
            onPartialBeatMap: cachedBeats == nil ? onPartialBeatMap : nil
        )

        if cachedHistogram == nil {
            try store(decoded.histogram, for: file, mediaRootURL: mediaRootURL)
        }

        let beatMap: TrackBeatMap?
        if let cachedBeats {
            beatMap = cachedBeats.beatMap
        } else {
            beatMap = BeatAnalyzer.analyze(
                kickEnvelope: decoded.kickEnvelope,
                framesPerSecond: decoded.framesPerSecond,
                duration: decoded.duration,
                checksum: decoded.histogram.checksum
            )
            try storeBeatMap(beatMap, for: file, mediaRootURL: mediaRootURL)
        }

        return TrackAnalysis(histogram: cachedHistogram ?? decoded.histogram, beatMap: beatMap)
    }

    private func loadCachedHistogram(for file: AudioFile, mediaRootURL: URL) throws -> TrackHistogram? {
        let metadataURL = try cacheMetadataURL(for: file, mediaRootURL: mediaRootURL)
        guard FileManager.default.fileExists(atPath: metadataURL.path) else {
            return nil
        }

        let metadataData = try Data(contentsOf: metadataURL)
        let metadata = try JSONDecoder().decode(CacheMetadata.self, from: metadataData)
        let currentValues = try file.url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let currentTimestamp = currentValues.contentModificationDate?.timeIntervalSinceReferenceDate

        guard metadata.sourceFileSize == currentValues.fileSize.map(Int64.init),
              metadata.sourceModificationTime == currentTimestamp else {
            return nil
        }

        let cacheURL = try cacheDirectory(for: mediaRootURL).appending(path: metadata.cacheFileName)
        guard FileManager.default.fileExists(atPath: cacheURL.path) else {
            return nil
        }

        let histogramData = try Data(contentsOf: cacheURL)
        let histogram = try JSONDecoder().decode(TrackHistogram.self, from: histogramData)
        guard histogram.version == TrackHistogram.version, histogram.checksum == metadata.checksum else {
            return nil
        }

        return histogram
    }

    private func store(_ histogram: TrackHistogram, for file: AudioFile, mediaRootURL: URL) throws {
        let directory = try cacheDirectory(for: mediaRootURL)
        let fileManager = FileManager.default
        let pathHash = stableHash(for: file.relativePath)
        let cacheFileName = "\(pathHash)-\(histogram.checksum).json"
        let cacheURL = directory.appending(path: cacheFileName)
        let metadataURL = try cacheMetadataURL(for: file, mediaRootURL: mediaRootURL)
        let values = try file.url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let metadata = CacheMetadata(
            checksum: histogram.checksum,
            cacheFileName: cacheFileName,
            sourceFileSize: values.fileSize.map(Int64.init),
            sourceModificationTime: values.contentModificationDate?.timeIntervalSinceReferenceDate
        )

        let histogramData = try JSONEncoder().encode(histogram)
        let metadataData = try JSONEncoder().encode(metadata)
        try histogramData.write(to: cacheURL, options: [.atomic])
        try metadataData.write(to: metadataURL, options: [.atomic])

        let prefix = "\(pathHash)-"
        let keepName = cacheFileName
        let siblings = try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        for sibling in siblings where sibling.lastPathComponent.hasPrefix(prefix) && sibling.lastPathComponent != keepName {
            try? fileManager.removeItem(at: sibling)
        }
    }

    private struct DecodedTrack {
        let histogram: TrackHistogram
        let kickEnvelope: [Float]
        let framesPerSecond: Double
        let duration: TimeInterval
    }

    /// Enough audio for a dependable tempo estimate on four-to-the-floor material.
    private static let partialAnalysisSeconds: Double = 100

    private func decodeTrack(
        for file: AudioFile,
        onProgress: @escaping @Sendable (Double) -> Void,
        onPartialBeatMap: (@Sendable (TrackBeatMap) -> Void)? = nil
    ) async throws -> DecodedTrack {
        let asset = AVURLAsset(url: file.url)
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        guard let track = tracks.first else {
            throw WorkerError.audioTrackMissing
        }

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]
        )
        output.alwaysCopiesSampleData = false

        guard reader.canAdd(output) else {
            throw WorkerError.assetReadFailed("AVAssetReader output setup failed.")
        }

        reader.add(output)
        guard reader.startReading() else {
            throw WorkerError.assetReadFailed(reader.error?.localizedDescription ?? "AVAssetReader failed to start.")
        }

        let formatDescriptions = try await track.load(.formatDescriptions)
        guard
            let formatDescription = formatDescriptions.first,
            let streamDescription = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription)
        else {
            throw WorkerError.assetReadFailed("Audio format description missing.")
        }

        let sampleRate = streamDescription.pointee.mSampleRate
        let channels = max(Int(streamDescription.pointee.mChannelsPerFrame), 1)
        let framesPerBucket = max(Int(sampleRate * TrackHistogram.bucketDuration), 1)
        let expectedBucketCount = file.duration.map { max(Int($0 / TrackHistogram.bucketDuration), 1) }

        var buckets: [HistogramBucket] = []
        var currentPeak: Float = 0
        var currentSquareSum: Float = 0
        var framesInBucket = 0
        var bufferCounter = 0
        var digest = SHA256()
        var kickBuilder = KickEnvelopeBuilder(sampleRate: sampleRate)
        var didEmitPartialBeatMap = false

        while reader.status == .reading {
            try Task.checkCancellation()

            guard let sampleBuffer = output.copyNextSampleBuffer() else {
                break
            }

            defer { CMSampleBufferInvalidate(sampleBuffer) }

            guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else {
                continue
            }

            let dataLength = CMBlockBufferGetDataLength(blockBuffer)
            guard dataLength > 0 else {
                continue
            }

            var rawBytes = Data(count: dataLength)
            let copyResult = rawBytes.withUnsafeMutableBytes { bytes in
                guard let baseAddress = bytes.baseAddress else {
                    return kCMBlockBufferBadCustomBlockSourceErr
                }
                return CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: dataLength, destination: baseAddress)
            }

            guard copyResult == noErr else {
                throw WorkerError.assetReadFailed("Failed to copy audio sample data.")
            }

            digest.update(data: rawBytes)

            rawBytes.withUnsafeBytes { bytes in
                guard let samples = bytes.bindMemory(to: Int16.self).baseAddress else {
                    return
                }

                let sampleCount = dataLength / MemoryLayout<Int16>.stride
                let frameCount = sampleCount / channels
                guard frameCount > 0 else {
                    return
                }

                for frameIndex in 0..<frameCount {
                    var framePeak: Float = 0
                    var frameSquareSum: Float = 0
                    var frameSum: Float = 0
                    let base = frameIndex * channels

                    for channelIndex in 0..<channels {
                        let sample = samples[base + channelIndex]
                        let signed = Float(sample) / Float(Int16.max)
                        let normalized = min(abs(signed), 1)
                        framePeak = max(framePeak, normalized)
                        frameSquareSum += normalized * normalized
                        frameSum += signed
                    }

                    // Signed mono feeds the kick-band filter; the histogram only ever needed magnitude.
                    kickBuilder.append(mono: Double(frameSum / Float(channels)))

                    currentPeak = max(currentPeak, framePeak)
                    currentSquareSum += frameSquareSum / Float(channels)
                    framesInBucket += 1

                    if framesInBucket == framesPerBucket {
                        buckets.append(
                            HistogramBucket(
                                peak: currentPeak,
                                rms: sqrt(currentSquareSum / Float(framesInBucket))
                            )
                        )
                        currentPeak = 0
                        currentSquareSum = 0
                        framesInBucket = 0
                    }
                }
            }

            if !didEmitPartialBeatMap,
               let onPartialBeatMap,
               Double(kickBuilder.envelope.count) / kickBuilder.framesPerSecond >= Self.partialAnalysisSeconds {
                didEmitPartialBeatMap = true
                let seconds = Double(kickBuilder.envelope.count) / kickBuilder.framesPerSecond
                if let partial = BeatAnalyzer.analyze(
                    kickEnvelope: kickBuilder.envelope,
                    framesPerSecond: kickBuilder.framesPerSecond,
                    duration: seconds,
                    checksum: "partial"
                ) {
                    onPartialBeatMap(partial)
                }
            }

            bufferCounter += 1
            if bufferCounter.isMultiple(of: 24) {
                if let expectedBucketCount {
                    onProgress(min(Double(buckets.count) / Double(expectedBucketCount), 1))
                }
                await Task.yield()
            }
        }

        if reader.status == .failed {
            throw WorkerError.assetReadFailed(reader.error?.localizedDescription ?? "Audio decode failed.")
        }

        if framesInBucket > 0 {
            buckets.append(
                HistogramBucket(
                    peak: currentPeak,
                    rms: sqrt(currentSquareSum / Float(framesInBucket))
                )
            )
        }

        let checksum = digest.finalize().map { String(format: "%02x", $0) }.joined()
        return DecodedTrack(
            histogram: TrackHistogram(checksum: checksum, buckets: buckets),
            kickEnvelope: kickBuilder.envelope,
            framesPerSecond: kickBuilder.framesPerSecond,
            duration: Double(buckets.count) * TrackHistogram.bucketDuration
        )
    }

    // MARK: - Beat cache

    private func beatCacheDirectory(for mediaRootURL: URL) throws -> URL {
        let directory = mediaRootURL
            .appending(path: ".app", directoryHint: .isDirectory)
            .appending(path: "beats", directoryHint: .isDirectory)

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try ensureBeatCacheVersion(in: directory)
        return directory
    }

    private func beatCacheURL(for file: AudioFile, mediaRootURL: URL) throws -> URL {
        try beatCacheDirectory(for: mediaRootURL)
            .appending(path: "\(stableHash(for: file.relativePath)).beats.json")
    }

    private func loadCachedBeatRecord(for file: AudioFile, mediaRootURL: URL) throws -> BeatCacheRecord? {
        let url = try beatCacheURL(for: file, mediaRootURL: mediaRootURL)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }

        let record = try JSONDecoder().decode(BeatCacheRecord.self, from: Data(contentsOf: url))
        let values = try file.url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        guard record.sourceFileSize == values.fileSize.map(Int64.init),
              record.sourceModificationTime == values.contentModificationDate?.timeIntervalSinceReferenceDate else {
            return nil
        }

        if let beatMap = record.beatMap, beatMap.version != TrackBeatMap.version {
            return nil
        }

        return record
    }

    private func storeBeatMap(_ beatMap: TrackBeatMap?, for file: AudioFile, mediaRootURL: URL) throws {
        let values = try file.url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let record = BeatCacheRecord(
            sourceFileSize: values.fileSize.map(Int64.init),
            sourceModificationTime: values.contentModificationDate?.timeIntervalSinceReferenceDate,
            beatMap: beatMap
        )

        try JSONEncoder()
            .encode(record)
            .write(to: try beatCacheURL(for: file, mediaRootURL: mediaRootURL), options: [.atomic])
    }

    private func ensureBeatCacheVersion(in directory: URL) throws {
        let fileManager = FileManager.default
        let versionURL = directory.appending(path: Self.versionFileName)

        if fileManager.fileExists(atPath: versionURL.path),
           let data = try? Data(contentsOf: versionURL),
           let version = try? JSONDecoder().decode(CacheVersion.self, from: data),
           version.schemaVersion == Self.beatSchemaVersion {
            return
        }

        for item in (try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? [] {
            try? fileManager.removeItem(at: item)
        }

        try JSONEncoder()
            .encode(CacheVersion(schemaVersion: Self.beatSchemaVersion))
            .write(to: versionURL, options: [.atomic])
    }

    private func cacheDirectory(for mediaRootURL: URL) throws -> URL {
        let directory = mediaRootURL
            .appending(path: ".app", directoryHint: .isDirectory)
            .appending(path: "histograms", directoryHint: .isDirectory)

        _ = try prepareCacheDirectory(for: mediaRootURL)
        return directory
    }

    private func cacheMetadataURL(for file: AudioFile, mediaRootURL: URL) throws -> URL {
        try cacheDirectory(for: mediaRootURL).appending(path: "\(stableHash(for: file.relativePath)).meta.json")
    }

    private func stableHash(for string: String) -> String {
        SHA256.hash(data: Data(string.utf8))
            .prefix(12)
            .map { String(format: "%02x", $0) }
            .joined()
    }

    private func ensureCacheVersion(in directory: URL) throws -> Bool {
        let fileManager = FileManager.default
        let versionURL = directory.appending(path: Self.versionFileName)

        guard fileManager.fileExists(atPath: versionURL.path) else {
            let contents = try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            if !contents.isEmpty {
                for item in contents {
                    try? fileManager.removeItem(at: item)
                }
                try writeCacheVersion(to: versionURL)
                return true
            }
            try writeCacheVersion(to: versionURL)
            return false
        }

        let data = try Data(contentsOf: versionURL)
        let version = try JSONDecoder().decode(CacheVersion.self, from: data)

        guard version.schemaVersion == Self.cacheSchemaVersion else {
            let contents = try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            for item in contents {
                try? fileManager.removeItem(at: item)
            }
            try writeCacheVersion(to: versionURL)
            return true
        }

        return false
    }

    private func writeCacheVersion(to url: URL) throws {
        let data = try JSONEncoder().encode(
            CacheVersion(schemaVersion: Self.cacheSchemaVersion)
        )
        try data.write(to: url, options: [.atomic])
    }
}
