import Foundation

/// Second-order lowpass section. Direct form I, one sample at a time, so it can run inside the
/// existing decode loop without buffering anything.
struct BiquadLowpass {
    private let b0: Double
    private let b1: Double
    private let b2: Double
    private let a1: Double
    private let a2: Double
    private var x1 = 0.0
    private var x2 = 0.0
    private var y1 = 0.0
    private var y2 = 0.0

    init(cutoff: Double, sampleRate: Double, q: Double = 0.707) {
        let w0 = 2 * Double.pi * cutoff / sampleRate
        let alpha = sin(w0) / (2 * q)
        let cosW0 = cos(w0)
        let a0 = 1 + alpha

        b0 = ((1 - cosW0) / 2) / a0
        b1 = (1 - cosW0) / a0
        b2 = ((1 - cosW0) / 2) / a0
        a1 = (-2 * cosW0) / a0
        a2 = (1 - alpha) / a0
    }

    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1
        x1 = x
        y2 = y1
        y1 = y
        return y
    }
}

/// Accumulates a kick-band (sub-110 Hz) RMS envelope while audio is decoded.
struct KickEnvelopeBuilder {
    /// Two cascaded sections: a single biquad leaks too much of the bassline through.
    private var first: BiquadLowpass
    private var second: BiquadLowpass
    private let hop: Int
    private var squareSum = 0.0
    private var samplesInHop = 0
    private(set) var envelope: [Float] = []
    let framesPerSecond: Double

    /// ~172 envelope frames per second, matching the resolution the tempo search assumes.
    static let targetFrameRate: Double = 172

    init(sampleRate: Double) {
        let hop = max(Int((sampleRate / Self.targetFrameRate).rounded()), 1)
        self.hop = hop
        framesPerSecond = sampleRate / Double(hop)
        first = BiquadLowpass(cutoff: 110, sampleRate: sampleRate)
        second = BiquadLowpass(cutoff: 110, sampleRate: sampleRate)
    }

    mutating func append(mono sample: Double) {
        let filtered = second.process(first.process(sample))
        squareSum += filtered * filtered
        samplesInHop += 1

        if samplesInHop == hop {
            envelope.append(Float(sqrt(squareSum / Double(hop))))
            squareSum = 0
            samplesInHop = 0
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
