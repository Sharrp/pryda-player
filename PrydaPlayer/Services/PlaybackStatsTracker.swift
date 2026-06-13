import Foundation

@MainActor
final class PlaybackStatsTracker {
    private struct InProgress {
        var trackPath: String
        var trackDuration: Double
        var startedAt: Date
        var startPosition: Double
        var startReason: StatsStartReason
        var sourceContext: String?
        var audibleAccumulator: Double
        var audibleSince: Date?
        var lastPosition: Double
        var furthestPosition: Double
        var seekCount: Int
    }

    private var store: StatsStore?
    private var current: InProgress?

    init(store: StatsStore? = nil) {
        self.store = store
    }

    func setStore(_ store: StatsStore?) {
        self.store = store
    }

    func startAttempt(
        file: AudioFile,
        reason: StatsStartReason,
        source: String?,
        position: Double,
        isPlaying: Bool
    ) {
        if current != nil {
            endAttempt(reason: .stopped, finalPosition: current?.lastPosition ?? 0)
        }
        current = InProgress(
            trackPath: file.relativePath,
            trackDuration: file.duration ?? 0,
            startedAt: Date(),
            startPosition: max(0, position),
            startReason: reason,
            sourceContext: source,
            audibleAccumulator: 0,
            audibleSince: isPlaying ? Date() : nil,
            lastPosition: max(0, position),
            furthestPosition: max(0, position),
            seekCount: 0
        )
        AppLogger.stats.debug("Attempt start: \(file.relativePath, privacy: .public) reason=\(reason.rawValue, privacy: .public)")
    }

    func endAttempt(reason: StatsEndReason, finalPosition: Double) {
        guard var attempt = current else { return }
        current = nil

        if let since = attempt.audibleSince {
            attempt.audibleAccumulator += max(0, Date().timeIntervalSince(since))
            attempt.audibleSince = nil
        }

        let endPosition = max(0, finalPosition)
        let record = PlayAttemptRecord(
            trackPath: attempt.trackPath,
            trackDuration: attempt.trackDuration,
            startedAt: attempt.startedAt,
            endedAt: Date(),
            startPosition: attempt.startPosition,
            endPosition: endPosition,
            startReason: attempt.startReason,
            endReason: reason,
            sourceContext: attempt.sourceContext,
            audibleSeconds: attempt.audibleAccumulator,
            furthestPosition: max(attempt.furthestPosition, endPosition),
            seekCount: attempt.seekCount
        )

        AppLogger.stats.debug("Attempt end: \(record.trackPath, privacy: .public) reason=\(reason.rawValue, privacy: .public) audible=\(Int(record.audibleSeconds), privacy: .public)s")

        guard let store else {
            AppLogger.stats.warning("Discarding attempt — no store configured")
            return
        }

        Task.detached { [record] in
            do {
                try await store.recordAttempt(record)
            } catch {
                AppLogger.stats.error("Stats write failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func setPlaying(_ playing: Bool, position: Double) {
        guard var attempt = current else { return }
        let wasPlaying = attempt.audibleSince != nil
        if wasPlaying != playing {
            if let since = attempt.audibleSince {
                attempt.audibleAccumulator += max(0, Date().timeIntervalSince(since))
            }
            attempt.audibleSince = playing ? Date() : nil
        }
        attempt.lastPosition = max(0, position)
        if attempt.lastPosition > attempt.furthestPosition {
            attempt.furthestPosition = attempt.lastPosition
        }
        current = attempt
    }

    func tick(position: Double) {
        guard var attempt = current else { return }
        attempt.lastPosition = max(0, position)
        if attempt.lastPosition > attempt.furthestPosition {
            attempt.furthestPosition = attempt.lastPosition
        }
        current = attempt
    }

    func recordSeek(to position: Double) {
        guard var attempt = current else { return }
        attempt.seekCount += 1
        attempt.lastPosition = max(0, position)
        if attempt.lastPosition > attempt.furthestPosition {
            attempt.furthestPosition = attempt.lastPosition
        }
        current = attempt
    }

    var hasCurrentAttempt: Bool { current != nil }
    var currentTrackPath: String? { current?.trackPath }
    var currentLastPosition: Double { current?.lastPosition ?? 0 }
}
