import Foundation

/// Beat grid and beat-presence curve for one track.
///
/// The grid is stored as explicit beat times rather than a tempo plus a phase: it costs a few
/// kilobytes, survives tempo drift and DJ mixes, and lets the renderer ask a single question —
/// "when is the next beat" — without redoing any arithmetic.
struct TrackBeatMap: Codable, Equatable, Sendable {
    static let version = 4
    /// Drive is sampled every 4 beats, so a boundary can land within ~1 beat of the real one.
    static let beatsPerDriveSample = 4
    /// A section must last at least a 16-beat phrase. House is built in phrases, but a track cut
    /// out of a mix will not start on one — so runs are constrained by length, not snapped to an
    /// absolute phrase lattice. This is what removes the second-scale flicker.
    static let minimumRunBeats = 16

    let version: Int
    let checksum: String
    let bpm: Double
    /// How much of the track this map actually describes. A provisional map built mid-decode
    /// covers only its prefix; past that point it knows nothing and must not be trusted.
    let analysedDuration: TimeInterval
    let beats: [Double]
    /// 0 = melodic / no kick, 1 = a steady kick is driving.
    let drive: [Float]

    init(checksum: String, bpm: Double, analysedDuration: TimeInterval, beats: [Double], drive: [Float]) {
        self.version = Self.version
        self.analysedDuration = analysedDuration
        self.checksum = checksum
        self.bpm = bpm
        self.beats = beats
        self.drive = drive
    }

    /// Whether this map describes the given position at all.
    func covers(_ time: TimeInterval) -> Bool {
        time <= analysedDuration
    }

    /// Beat-presence at a playback position, 0 when the track has no analysis for it.
    func drive(at time: TimeInterval) -> Float {
        guard !drive.isEmpty else {
            return 0
        }

        // Before the first beat, the opening phrase's own value is the best answer.
        let section = (beatIndex(at: time) ?? 0) / Self.beatsPerDriveSample
        guard drive.indices.contains(section) else {
            return drive[drive.count - 1]
        }

        return drive[section]
    }

    /// Index of the last beat at or before `time`, or nil when `time` precedes the first beat.
    func beatIndex(at time: TimeInterval) -> Int? {
        guard let first = beats.first, time >= first else {
            return nil
        }

        var low = 0
        var high = beats.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if beats[mid] <= time {
                low = mid
            } else {
                high = mid - 1
            }
        }

        return low
    }

    /// Progress from the beat at or before `time` to the next one, in 0..<1.
    func beatPhase(at time: TimeInterval) -> Double {
        guard let index = beatIndex(at: time) else {
            return 0
        }

        let start = beats[index]
        let end = beats.indices.contains(index + 1) ? beats[index + 1] : start + 60 / max(bpm, 1)
        guard end > start else {
            return 0
        }

        return min(max((time - start) / (end - start), 0), 1)
    }
}
