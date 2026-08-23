import Foundation
import Testing

@testable import PrydaPlayer

struct BeatAnalyzerTests {
    private let framesPerSecond = 172.0

    /// Kick-band envelope of a four-on-the-floor pattern: a sharp thump on every beat over a
    /// quiet bass bed.
    private func kickTrain(bpm: Double, seconds: Double, phase: Double = 0, level: Double = 1) -> [Float] {
        let count = Int(seconds * framesPerSecond)
        let period = 60 * framesPerSecond / bpm
        var envelope = [Double](repeating: 0.02, count: count)

        var position = phase * framesPerSecond
        while position < Double(count) {
            let start = Int(position)
            for offset in 0..<12 where start + offset < count {
                envelope[start + offset] += level * exp(-Double(offset) / 3.0)
            }
            position += period
        }

        return envelope.map(Float.init)
    }

    @Test("Recovers tempo from a synthetic kick train", arguments: [125.0, 126.0, 128.0, 130.0, 132.0])
    func recoversTempo(bpm: Double) throws {
        let seconds = 90.0
        let map = try #require(BeatAnalyzer.analyze(
            kickEnvelope: kickTrain(bpm: bpm, seconds: seconds),
            framesPerSecond: framesPerSecond,
            duration: seconds,
            checksum: "test"
        ))

        #expect(abs(map.bpm - bpm) < 0.15)
    }

    @Test("Places the beat grid on the kicks")
    func placesGridOnKicks() throws {
        let seconds = 90.0
        let phase = 0.21
        let map = try #require(BeatAnalyzer.analyze(
            kickEnvelope: kickTrain(bpm: 128, seconds: seconds, phase: phase),
            framesPerSecond: framesPerSecond,
            duration: seconds,
            checksum: "test"
        ))

        let first = try #require(map.beats.first)
        #expect(abs(first - phase) < 0.02)

        // The last beat must still sit on a kick: this is the drift the fine tempo search exists for.
        let last = try #require(map.beats.last)
        let expected = phase + (60 / 128) * Double(map.beats.count - 1)
        #expect(abs(last - expected) < 0.02)
    }

    @Test("Never reports a section shorter than a 16-beat phrase")
    func neverReportsShortSections() throws {
        let seconds = 180.0
        let bpm = 128.0
        var envelope = kickTrain(bpm: bpm, seconds: seconds)

        // A two-second hole, far shorter than a phrase: the kind of dip that used to make the
        // classification flicker. It must be absorbed.
        let holeStart = Int(60 * framesPerSecond)
        for index in holeStart..<(holeStart + Int(2 * framesPerSecond)) {
            envelope[index] = 0.02
        }

        let map = try #require(BeatAnalyzer.analyze(
            kickEnvelope: envelope,
            framesPerSecond: framesPerSecond,
            duration: seconds,
            checksum: "test"
        ))

        #expect(map.drive.allSatisfy { $0 == 0 || $0 == 1 })

        let minimumSamples = TrackBeatMap.minimumRunBeats / TrackBeatMap.beatsPerDriveSample
        var index = 0
        while index < map.drive.count {
            var runEnd = index
            while runEnd < map.drive.count, map.drive[runEnd] == map.drive[index] {
                runEnd += 1
            }
            let isWholeTrack = index == 0 && runEnd == map.drive.count
            #expect(isWholeTrack || runEnd - index >= minimumSamples)
            index = runEnd
        }
    }

    @Test("Reports drive while the kick plays and none while it is absent")
    func reportsDrive() throws {
        let seconds = 60.0
        var envelope = kickTrain(bpm: 128, seconds: seconds)
        // Silence the kick across the middle third, leaving a quiet melodic bed.
        let third = envelope.count / 3
        for index in third..<(2 * third) {
            envelope[index] = 0.02
        }

        let map = try #require(BeatAnalyzer.analyze(
            kickEnvelope: envelope,
            framesPerSecond: framesPerSecond,
            duration: seconds,
            checksum: "test"
        ))

        #expect(map.drive(at: 5) > 0.6)
        #expect(map.drive(at: seconds / 2) < 0.2)
        #expect(map.drive(at: seconds - 5) > 0.6)
    }

    /// Exercises the path the app actually uses: raw samples -> kick-band filter -> envelope ->
    /// analyser. A synthetic mix of a 55 Hz kick and a loud 900 Hz tone the filter must reject.
    @Test("Recovers tempo from synthesised audio through the envelope builder")
    func recoversTempoFromAudioSamples() throws {
        let sampleRate = 44100.0
        let bpm = 128.0
        let seconds = 40.0
        let samplesPerBeat = sampleRate * 60 / bpm

        let builder = try #require(KickEnvelopeBuilder(sampleRate: sampleRate))
        let total = Int(sampleRate * seconds)
        for index in 0..<total {
            let time = Double(index) / sampleRate
            let intoBeat = Double(index).truncatingRemainder(dividingBy: samplesPerBeat) / sampleRate
            let kick = exp(-intoBeat * 22) * sin(2 * .pi * 55 * intoBeat)
            let melody = 0.6 * sin(2 * .pi * 900 * time)
            builder.append(mono: kick + melody)
        }
        builder.finish()

        let map = try #require(BeatAnalyzer.analyze(
            kickEnvelope: builder.envelope,
            framesPerSecond: builder.framesPerSecond,
            duration: seconds,
            checksum: "test"
        ))

        #expect(abs(map.bpm - bpm) < 0.2)
        #expect(map.drive(at: 20) > 0.5)
    }

    @Test("Rejects material too short to analyse")
    func rejectsShortMaterial() {
        #expect(BeatAnalyzer.analyze(
            kickEnvelope: [Float](repeating: 0.1, count: 50),
            framesPerSecond: framesPerSecond,
            duration: 0.3,
            checksum: "test"
        ) == nil)
    }

    @Test("Looks up beat index and phase")
    func looksUpBeatIndexAndPhase() {
        let map = TrackBeatMap(checksum: "test", bpm: 120, analysedDuration: 3, beats: [1.0, 1.5, 2.0, 2.5], drive: [1])

        #expect(map.beatIndex(at: 0.5) == nil)
        #expect(map.beatIndex(at: 1.0) == 0)
        #expect(map.beatIndex(at: 1.7) == 1)
        #expect(map.beatIndex(at: 99) == 3)
        #expect(abs(map.beatPhase(at: 1.75) - 0.5) < 0.001)
        #expect(map.covers(2.9))
        #expect(!map.covers(3.1))
    }
}
