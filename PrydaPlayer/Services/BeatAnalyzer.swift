import Accelerate
import Foundation

/// Coefficients for a second-order lowpass section, laid out the way `vDSP_biquad` wants them:
/// `b0, b1, b2, a1, a2`, already normalised by `a0`.
struct BiquadLowpassCoefficients {
    let values: [Double]

    init(cutoff: Double, sampleRate: Double, q: Double = 0.707) {
        let w0 = 2 * Double.pi * cutoff / sampleRate
        let alpha = sin(w0) / (2 * q)
        let cosW0 = cos(w0)
        let a0 = 1 + alpha

        values = [
            ((1 - cosW0) / 2) / a0,
            (1 - cosW0) / a0,
            ((1 - cosW0) / 2) / a0,
            (-2 * cosW0) / a0,
            (1 - alpha) / a0
        ]
    }
}

/// Accumulates a kick-band (sub-110 Hz) RMS envelope while audio is decoded.
///
/// Two cascaded 110 Hz sections — a single biquad leaks too much of the bassline through — run
/// through `vDSP_biquadD` a block at a time, carrying filter state between blocks. It is a class
/// because the Accelerate setup object has to be destroyed exactly once.
final class KickEnvelopeBuilder {
    /// ~172 envelope frames per second, matching the resolution the tempo search assumes.
    static let targetFrameRate: Double = 172
    private static let sectionCount = 2
    private static let stagingBatch = 4096

    let framesPerSecond: Double
    private(set) var envelope: [Float] = []

    private let hop: Int
    private let setup: vDSP_biquad_SetupD
    private var delay: [Double]
    private var filtered: [Double] = []
    private var staging: [Double] = []
    private var squareSum = 0.0
    private var samplesInHop = 0

    init?(sampleRate: Double) {
        guard sampleRate > 0 else {
            return nil
        }

        let section = BiquadLowpassCoefficients(cutoff: 110, sampleRate: sampleRate).values
        var coefficients = section + section
        guard let setup = vDSP_biquad_CreateSetupD(&coefficients, vDSP_Length(Self.sectionCount)) else {
            return nil
        }

        let hop = max(Int((sampleRate / Self.targetFrameRate).rounded()), 1)
        self.hop = hop
        self.setup = setup
        framesPerSecond = sampleRate / Double(hop)
        // vDSP_biquadD carries two samples per section plus two more between calls.
        delay = [Double](repeating: 0, count: 2 * Self.sectionCount + 2)
    }

    deinit {
        vDSP_biquad_DestroySetupD(setup)
    }

    /// Filters a block of mono samples and folds them into the envelope. The decoder uses this.
    func append(mono samples: UnsafePointer<Double>, count: Int) {
        guard count > 0 else {
            return
        }

        if filtered.count < count {
            filtered = [Double](repeating: 0, count: count)
        }

        filtered.withUnsafeMutableBufferPointer { output in
            guard let out = output.baseAddress else {
                return
            }

            delay.withUnsafeMutableBufferPointer { delayBuffer in
                guard let delayPointer = delayBuffer.baseAddress else {
                    return
                }
                vDSP_biquadD(setup, delayPointer, samples, 1, out, 1, vDSP_Length(count))
            }

            accumulate(out, count: count)
        }
    }

    /// One sample at a time, batched behind the block form. Used by tests and synthetic sources.
    func append(mono sample: Double) {
        staging.append(sample)
        if staging.count >= Self.stagingBatch {
            flushStaging()
        }
    }

    /// Pushes anything still batched into the envelope. Call once the source is exhausted.
    func finish() {
        flushStaging()
    }

    private func flushStaging() {
        guard !staging.isEmpty else {
            return
        }

        let batch = staging
        staging.removeAll(keepingCapacity: true)
        batch.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress else {
                return
            }
            append(mono: base, count: buffer.count)
        }
    }

    private func accumulate(_ samples: UnsafePointer<Double>, count: Int) {
        var offset = 0
        while offset < count {
            let take = min(hop - samplesInHop, count - offset)
            var sum = 0.0
            vDSP_svesqD(samples + offset, 1, &sum, vDSP_Length(take))

            squareSum += sum
            samplesInHop += take
            offset += take

            if samplesInHop == hop {
                envelope.append(Float(sqrt(squareSum / Double(hop))))
                squareSum = 0
                samplesInHop = 0
            }
        }
    }
}

enum BeatAnalyzer {
    /// Everything in this library sits between 125 and 132 BPM. Searching a hair wider keeps
    /// edge cases (Rymd lands on 125.00) off the boundary, while still being narrow enough that
    /// the search cannot latch onto a half- or double-time alias.
    static let minBPM: Double = 120
    static let maxBPM: Double = 136

    private static let refineSpan: Double = 1.5
    private static let refineStep: Double = 0.01
    /// Kick loudness, relative to the track's loud sections, at which drive reaches 1.
    private static let levelKnee: Double = 0.25
    private static let driveEnter: Double = 0.5
    private static let driveExit: Double = 0.35

    static func analyze(
        kickEnvelope: [Float],
        framesPerSecond: Double,
        duration: TimeInterval,
        checksum: String
    ) -> TrackBeatMap? {
        guard framesPerSecond > 0, duration > 0 else {
            return nil
        }

        let envelope = kickEnvelope.map(Double.init)
        let minLag = Int((framesPerSecond * 60 / maxBPM).rounded(.down))
        guard envelope.count > minLag * 8 else {
            return nil
        }

        let onset = flux(of: envelope)
        guard let coarse = coarseTempo(onset: onset, framesPerSecond: framesPerSecond) else {
            return nil
        }

        // Phase comes from kick energy above the track's own median, not from broadband onsets:
        // scoring onsets locks onto offbeat hats and lands the grid half a beat out.
        let thump = thumpSignal(from: envelope)
        let (bpm, phase) = refineTempo(thump: thump, around: coarse, framesPerSecond: framesPerSecond)

        let period = 60 / bpm
        var beats: [Double] = []
        var time = phase
        while time < duration {
            beats.append(time)
            time += period
        }

        guard beats.count > 4 else {
            return nil
        }

        return TrackBeatMap(
            checksum: checksum,
            bpm: bpm,
            analysedDuration: duration,
            beats: beats,
            drive: driveCurve(
                envelope: envelope,
                beats: beats,
                bpm: bpm,
                framesPerSecond: framesPerSecond
            )
        )
    }

    // MARK: - Stages

    /// Half-wave-rectified difference of the log envelope: emphasises attacks, ignores level.
    private static func flux(of envelope: [Double]) -> [Double] {
        var result = [Double](repeating: 0, count: envelope.count)
        var previous = log(envelope.first.map { $0 + 1e-6 } ?? 1e-6)
        for index in envelope.indices {
            let current = log(envelope[index] + 1e-6)
            result[index] = max(current - previous, 0)
            previous = current
        }
        return result
    }

    /// Autocorrelation over the plausible beat periods, each lag reinforced by its own multiples
    /// so a genuine pulse outscores a lag that happens to line up once.
    private static func coarseTempo(onset: [Double], framesPerSecond: Double) -> Double? {
        let mean = onset.reduce(0, +) / Double(onset.count)
        let centered = onset.map { $0 - mean }
        let energy = centered.reduce(0) { $0 + $1 * $1 }
        guard energy > 0 else {
            return nil
        }

        let minLag = Int((framesPerSecond * 60 / maxBPM).rounded(.down))
        let maxLag = Int((framesPerSecond * 60 / minBPM).rounded(.up))
        guard maxLag > minLag, centered.count > maxLag * 4 else {
            return nil
        }

        func autocorrelation(lag: Int) -> Double {
            guard lag < centered.count else {
                return 0
            }
            var sum = 0.0
            for index in 0..<(centered.count - lag) {
                sum += centered[index] * centered[index + lag]
            }
            return sum / energy
        }

        var bestLag = minLag
        var bestScore = -Double.infinity
        for lag in minLag...maxLag {
            var score = autocorrelation(lag: lag)
            for multiple in 2...4 {
                score += 0.5 * autocorrelation(lag: lag * multiple)
            }

            if score > bestScore {
                bestScore = score
                bestLag = lag
            }
        }

        return 60 * framesPerSecond / Double(bestLag)
    }

    /// Kick energy above the track median. Sustained bass sits near the median and drops out;
    /// the thump survives.
    private static func thumpSignal(from envelope: [Double]) -> [Double] {
        let median = envelope.sorted()[envelope.count / 2]
        return envelope.map { max($0 - median, 0) }
    }

    /// The coarse stage is limited by the integer lag grid — about 1.5 BPM near 126, which drifts
    /// half a beat across a nine-minute track. Maximising the comb score over a fine tempo grid
    /// pins it down to the hundredth.
    private static func refineTempo(
        thump: [Double],
        around coarse: Double,
        framesPerSecond: Double
    ) -> (bpm: Double, phase: TimeInterval) {
        var bestBPM = coarse
        var bestPhase = 0.0
        var bestScore = -Double.infinity

        var bpm = max(coarse - refineSpan, minBPM)
        let upperBound = min(coarse + refineSpan, maxBPM)
        while bpm <= upperBound {
            let (score, phase) = combScore(thump: thump, bpm: bpm, framesPerSecond: framesPerSecond)
            if score > bestScore {
                bestScore = score
                bestBPM = bpm
                bestPhase = phase
            }
            bpm += refineStep
        }

        return (bestBPM, bestPhase)
    }

    /// Best phase for a tempo, and the average kick energy its beat positions collect.
    private static func combScore(
        thump: [Double],
        bpm: Double,
        framesPerSecond: Double
    ) -> (score: Double, phase: TimeInterval) {
        let period = 60 * framesPerSecond / bpm
        let offsets = Int(period.rounded(.up))
        guard offsets > 0 else {
            return (0, 0)
        }

        var bestScore = -Double.infinity
        var bestOffset = 0
        for offset in 0..<offsets {
            var sum = 0.0
            var count = 0
            var position = Double(offset)
            while position < Double(thump.count) {
                sum += thump[Int(position)]
                count += 1
                position += period
            }

            let score = count > 0 ? sum / Double(count) : 0
            if score > bestScore {
                bestScore = score
                bestOffset = offset
            }
        }

        return (bestScore, Double(bestOffset) / framesPerSecond)
    }

    /// Confidence that a steady kick is playing, sampled every 4 beats and then segmented so no
    /// run is shorter than a phrase. Returns 1 for driving sections and 0 for melodic ones — the
    /// boundaries are decided here, once, rather than re-derived by the renderer every frame.
    private static func driveCurve(
        envelope: [Double],
        beats: [Double],
        bpm: Double,
        framesPerSecond: Double
    ) -> [Float] {
        let raw = rawDrive(envelope: envelope, beats: beats, bpm: bpm, framesPerSecond: framesPerSecond)
        guard !raw.isEmpty else {
            return []
        }

        return segment(raw).map { $0 ? 1 : 0 }
    }

    private static func rawDrive(
        envelope: [Double],
        beats: [Double],
        bpm: Double,
        framesPerSecond: Double
    ) -> [Double] {
        let period = 60 * framesPerSecond / bpm
        let lag = Int(period.rounded())
        let window = Int((period * Double(TrackBeatMap.beatsPerDriveSample)).rounded())
        guard lag > 0, window > lag, let firstBeat = beats.first else {
            return []
        }

        let sorted = envelope.sorted()
        let loud = sorted[min(Int(Double(sorted.count) * 0.95), sorted.count - 1)]
        guard loud > 0 else {
            return []
        }

        var result: [Double] = []
        var start = max(Int(firstBeat * framesPerSecond), 0)
        while start + window <= envelope.count {
            let segment = Array(envelope[start..<(start + window)])
            let mean = segment.reduce(0, +) / Double(segment.count)
            let centered = segment.map { $0 - mean }

            var energy = 0.0
            var correlation = 0.0
            for index in centered.indices {
                energy += centered[index] * centered[index]
                if index + lag < centered.count {
                    correlation += centered[index] * centered[index + lag]
                }
            }

            let periodicity = energy > 0 ? min(max(correlation / energy * 2, 0), 1) : 0
            result.append(sqrt(periodicity) * min(mean / loud / levelKnee, 1))
            start += window
        }

        return result
    }

    /// Threshold with hysteresis, then absorb any run shorter than a phrase into its neighbours.
    private static func segment(_ raw: [Double]) -> [Bool] {
        let minimumRun = max(TrackBeatMap.minimumRunBeats / TrackBeatMap.beatsPerDriveSample, 1)
        var state = raw[0] >= driveEnter
        var flags = raw.map { value -> Bool in
            state = state ? value >= driveExit : value >= driveEnter
            return state
        }

        var didChange = true
        while didChange {
            didChange = false
            var index = 0
            while index < flags.count {
                var runEnd = index
                while runEnd < flags.count, flags[runEnd] == flags[index] {
                    runEnd += 1
                }

                // Never flip a run that is the entire track.
                if runEnd - index < minimumRun, !(index == 0 && runEnd == flags.count) {
                    for position in index..<runEnd {
                        flags[position].toggle()
                    }
                    didChange = true
                }

                index = runEnd
            }
        }

        return flags
    }

}
