import Foundation

/// Produces the histogram and beat grid for one track, reading the audio only when the caches
/// cannot answer.
///
/// Stateless and `Sendable`, so several of these run at once — each job touches only its own
/// track's cache files.
struct TrackAnalysisWorker: Sendable {
    enum Outcome: Sendable {
        case analysed(TrackAnalysis)
        /// The file is an iCloud placeholder. A download was requested; try again later.
        case notLocalYet
    }

    let cache: AnalysisCache

    func analyse(
        file: AudioFile,
        onProgress: @escaping @Sendable (Double) -> Void,
        onPartialBeatMap: (@Sendable (TrackBeatMap) -> Void)? = nil
    ) async throws -> Outcome {
        guard isLocallyAvailable(file.url) else {
            try? FileManager.default.startDownloadingUbiquitousItem(at: file.url)
            return .notLocalYet
        }

        let cachedHistogram = cache.loadHistogram(for: file)
        let cachedBeats = cache.loadBeatRecord(for: file)

        if let cachedHistogram, let cachedBeats {
            return .analysed(TrackAnalysis(histogram: cachedHistogram, beatMap: cachedBeats.beatMap))
        }

        // The histogram survived a beat-format change. Re-run detection over the cached envelope
        // rather than re-reading the whole file — this is the path that keeps a `TrackBeatMap`
        // version bump from rebuilding the entire library.
        if let cachedHistogram, cachedBeats == nil, let envelope = cache.loadEnvelope(for: file) {
            let beatMap = BeatAnalyzer.analyze(
                kickEnvelope: envelope.samples,
                framesPerSecond: envelope.framesPerSecond,
                duration: envelope.duration,
                checksum: cachedHistogram.checksum
            )
            try? cache.storeBeatMap(beatMap, for: file)
            if let beatMap {
                onPartialBeatMap?(beatMap)
            }
            return .analysed(TrackAnalysis(histogram: cachedHistogram, beatMap: beatMap))
        }

        // A provisional grid off the first ~100s is only worth publishing when nothing better is
        // cached and someone is actually waiting on it.
        var onPartialEnvelope: (@Sendable (TrackDecoder.PartialEnvelope) -> Void)?
        if cachedBeats == nil, let onPartialBeatMap {
            onPartialEnvelope = { partial in
                guard let provisional = BeatAnalyzer.analyze(
                    kickEnvelope: partial.samples,
                    framesPerSecond: partial.framesPerSecond,
                    duration: partial.seconds,
                    checksum: "partial"
                ) else {
                    return
                }
                onPartialBeatMap(provisional)
            }
        }

        let decoded = try await TrackDecoder.decode(
            url: file.url,
            expectedDuration: file.duration,
            onProgress: onProgress,
            onPartialEnvelope: onPartialEnvelope
        )

        let decodedHistogram = TrackHistogram(checksum: decoded.checksum, buckets: decoded.buckets)
        if cachedHistogram == nil {
            try? cache.storeHistogram(decodedHistogram, for: file)
        }
        try? cache.storeEnvelope(decoded, for: file)

        let beatMap: TrackBeatMap?
        if let cachedBeats {
            beatMap = cachedBeats.beatMap
        } else {
            beatMap = BeatAnalyzer.analyze(
                kickEnvelope: decoded.kickEnvelope,
                framesPerSecond: decoded.framesPerSecond,
                duration: decoded.duration,
                checksum: decoded.checksum
            )
            try? cache.storeBeatMap(beatMap, for: file)
        }

        return .analysed(
            TrackAnalysis(histogram: cachedHistogram ?? decodedHistogram, beatMap: beatMap)
        )
    }

    private func isLocallyAvailable(_ url: URL) -> Bool {
        guard
            let values = try? url.resourceValues(forKeys: [
                .isUbiquitousItemKey,
                .ubiquitousItemDownloadingStatusKey
            ])
        else {
            return true
        }

        guard values.isUbiquitousItem == true else {
            return true
        }

        return values.ubiquitousItemDownloadingStatus == .current
    }
}
