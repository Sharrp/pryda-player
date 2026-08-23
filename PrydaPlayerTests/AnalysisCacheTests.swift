import Foundation
import Testing
@testable import PrydaPlayer

/// The envelope cache is what keeps a beat-algorithm change from re-decoding the whole library,
/// so a silent round-trip bug here looks exactly like "everything is rebuilding again".
struct AnalysisCacheTests {
    private func makeRoot() throws -> URL {
        let root = URL.temporaryDirectory.appending(path: "pryda-cache-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func makeTrack(in root: URL, named name: String = "track.m4a") throws -> AudioFile {
        let url = root.appending(path: name)
        try Data(repeating: 7, count: 2048).write(to: url)
        return AudioFile(
            url: url,
            relativePath: name,
            filename: name,
            displayName: name,
            artistName: nil,
            titleName: name,
            eventName: nil,
            trackNumber: nil,
            isMix: false,
            parentFolder: "",
            duration: 300
        )
    }

    @Test("Round-trips a kick envelope through the cache")
    func roundTripsEnvelope() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let file = try makeTrack(in: root)
        let cache = AnalysisCache(mediaRootURL: root)
        try AnalysisCache.prepare(mediaRootURL: root)

        let samples = (0..<5000).map { Float(sin(Double($0) / 37)) * 0.25 }
        let decoded = DecodedTrack(
            checksum: "abc123",
            buckets: [],
            kickEnvelope: samples,
            framesPerSecond: 172.265625,
            duration: 290.5
        )

        #expect(cache.loadEnvelope(for: file) == nil)
        try cache.storeEnvelope(decoded, for: file)

        let loaded = try #require(cache.loadEnvelope(for: file))
        #expect(loaded.samples == samples)
        #expect(loaded.framesPerSecond == decoded.framesPerSecond)
        #expect(loaded.duration == decoded.duration)
    }

    @Test("Treats an envelope from a changed source file as a miss")
    func rejectsStaleEnvelope() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let file = try makeTrack(in: root)
        let cache = AnalysisCache(mediaRootURL: root)
        try AnalysisCache.prepare(mediaRootURL: root)
        try cache.storeEnvelope(
            DecodedTrack(checksum: "abc", buckets: [], kickEnvelope: [1, 2, 3], framesPerSecond: 172, duration: 1),
            for: file
        )
        #expect(cache.loadEnvelope(for: file) != nil)

        try Data(repeating: 9, count: 4096).write(to: file.url)
        #expect(cache.loadEnvelope(for: file) == nil)
    }

    @Test("Keeps histograms when only the beat cache is invalidated")
    func histogramSurvivesBeatInvalidation() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let file = try makeTrack(in: root)
        let cache = AnalysisCache(mediaRootURL: root)
        try AnalysisCache.prepare(mediaRootURL: root)

        try cache.storeHistogram(
            TrackHistogram(checksum: "abc", buckets: [HistogramBucket(peak: 0.5, rms: 0.2)]),
            for: file
        )
        try cache.storeBeatMap(nil, for: file)

        // Simulate a beat-format bump: the stamp no longer matches, so `beats/` is emptied.
        let beatsVersionURL = root
            .appending(path: ".app", directoryHint: .isDirectory)
            .appending(path: "beats", directoryHint: .isDirectory)
            .appending(path: "cache-version.json")
        try Data("{\"schemaVersion\":-1}".utf8).write(to: beatsVersionURL)
        try AnalysisCache.prepare(mediaRootURL: root)

        #expect(cache.loadBeatRecord(for: file) == nil)
        #expect(cache.loadHistogram(for: file) != nil)
    }

    @Test("Reads a corrupt cache as a miss rather than an error")
    func toleratesCorruptCache() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let file = try makeTrack(in: root)
        let cache = AnalysisCache(mediaRootURL: root)
        try AnalysisCache.prepare(mediaRootURL: root)
        try cache.storeEnvelope(
            DecodedTrack(checksum: "abc", buckets: [], kickEnvelope: [1, 2, 3], framesPerSecond: 172, duration: 1),
            for: file
        )

        let envelopeDirectory = root
            .appending(path: ".app", directoryHint: .isDirectory)
            .appending(path: "envelopes", directoryHint: .isDirectory)
        for item in try FileManager.default.contentsOfDirectory(at: envelopeDirectory, includingPropertiesForKeys: nil)
        where item.pathExtension == "env" {
            try Data(repeating: 0, count: 12).write(to: item)
        }

        #expect(cache.loadEnvelope(for: file) == nil)
    }
}
