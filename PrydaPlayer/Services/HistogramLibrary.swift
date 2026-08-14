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
            return
        }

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

                let histogram = try await worker.loadOrGenerateHistogram(
                    for: job.file,
                    mediaRootURL: mediaRootURL,
                    onProgress: onProgress
                )

                await MainActor.run {
                    self.finish(job: job, result: .success(histogram))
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

    private func finish(job: Job, result: Result<TrackHistogram, Error>) {
        activeTask = nil
        activeJob = nil
        indexProgress.currentFraction = nil

        switch result {
        case .success(let histogram):
            entryStates[job.file.id] = .ready(histogram)
            if currentFile?.id == job.file.id {
                currentTrackState = .ready(histogram)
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

private actor HistogramWorker {
    private static let cacheSchemaVersion = TrackHistogram.version
    private static let versionFileName = "cache-version.json"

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

    func loadOrGenerateHistogram(
        for file: AudioFile,
        mediaRootURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> TrackHistogram {
        if let cached = try loadCachedHistogram(for: file, mediaRootURL: mediaRootURL) {
            return cached
        }

        let generated = try await generateHistogram(for: file, onProgress: onProgress)
        try store(generated, for: file, mediaRootURL: mediaRootURL)
        return generated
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

    private func generateHistogram(
        for file: AudioFile,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> TrackHistogram {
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
                    let base = frameIndex * channels

                    for channelIndex in 0..<channels {
                        let sample = samples[base + channelIndex]
                        let normalized = min(abs(Float(sample)) / Float(Int16.max), 1)
                        framePeak = max(framePeak, normalized)
                        frameSquareSum += normalized * normalized
                    }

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
        return TrackHistogram(checksum: checksum, buckets: buckets)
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
