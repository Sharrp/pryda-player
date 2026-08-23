import CryptoKit
import Foundation

/// One decode pass yields both artifacts. They are cached separately so a change to one analysis
/// does not throw away the other.
struct TrackAnalysis: Sendable {
    let histogram: TrackHistogram
    let beatMap: TrackBeatMap?
}

/// On-disk caches for derived analysis, all under `<media-root>/.app/`.
///
/// Three caches with independent version stamps:
/// - `histograms/` — seek-band buckets, versioned by `TrackHistogram.version`
/// - `beats/` — the beat grid, versioned by the beat *algorithm* (`TrackBeatMap.version`)
/// - `envelopes/` — the kick-band envelope, versioned by the *decode* format
///
/// The envelope cache is the one that keeps beat work cheap. Without it, every bump of
/// `TrackBeatMap.version` wipes `beats/` and forces a full re-decode of the library even though
/// the histograms on disk are still perfectly good — which is exactly what made the app look like
/// it was rebuilding everything from scratch. With it, a beat-algorithm change re-runs detection
/// from a few hundred kilobytes of cached envelope instead of re-reading the audio.
///
/// Free of shared mutable state, so any number of decode tasks can use it at once: every method
/// touches only the files belonging to the track it was handed.
struct AnalysisCache: Sendable {
    /// Bump only when the decode or the kick-band filter changes, not when the beat algorithm does.
    static let envelopeVersion = 1
    private static let versionFileName = "cache-version.json"

    let mediaRootURL: URL

    struct BeatRecord: Codable, Sendable {
        let sourceFileSize: Int64?
        let sourceModificationTime: TimeInterval?
        /// Nil means "analysed, no usable beat" — cached so the decode is not repeated forever.
        let beatMap: TrackBeatMap?
    }

    struct CachedEnvelope: Sendable {
        let samples: [Float]
        let framesPerSecond: Double
        let duration: TimeInterval
    }

    private struct HistogramMetadata: Codable {
        let checksum: String
        let cacheFileName: String
        let sourceFileSize: Int64?
        let sourceModificationTime: TimeInterval?
    }

    private struct EnvelopeHeader: Codable {
        let version: Int
        let framesPerSecond: Double
        let duration: TimeInterval
        let sampleCount: Int
        let checksum: String
        let sourceFileSize: Int64?
        let sourceModificationTime: TimeInterval?
    }

    private struct CacheVersion: Codable {
        let schemaVersion: Int
    }

    private struct SourceStamp: Equatable {
        let fileSize: Int64?
        let modificationTime: TimeInterval?
    }

    // MARK: - Setup

    /// Creates the cache directories and drops any whose version stamp no longer matches.
    /// Returns true when the *histogram* cache was invalidated, so callers can reset their state.
    @discardableResult
    static func prepare(mediaRootURL: URL) throws -> Bool {
        let cache = AnalysisCache(mediaRootURL: mediaRootURL)
        let histogramInvalidated = try cache.prepareDirectory(
            cache.directory(named: "histograms"),
            version: TrackHistogram.version
        )
        _ = try cache.prepareDirectory(cache.directory(named: "beats"), version: TrackBeatMap.version)
        _ = try cache.prepareDirectory(cache.directory(named: "envelopes"), version: envelopeVersion)
        return histogramInvalidated
    }

    // MARK: - Histogram

    /// Reads the cached histogram, or nil when there isn't a usable one.
    ///
    /// A cache that cannot be read is a miss, never an error. Treating a truncated or stale file
    /// as a failed job would park the track in `.unavailable` and never retry it.
    func loadHistogram(for file: AudioFile) -> TrackHistogram? {
        let directory = directory(named: "histograms")
        let metadataURL = directory.appending(path: "\(pathHash(for: file)).meta.json")

        guard
            let metadataData = try? Data(contentsOf: metadataURL),
            let metadata = try? JSONDecoder().decode(HistogramMetadata.self, from: metadataData),
            let stamp = sourceStamp(for: file),
            metadata.sourceFileSize == stamp.fileSize,
            metadata.sourceModificationTime == stamp.modificationTime,
            let histogramData = try? Data(contentsOf: directory.appending(path: metadata.cacheFileName)),
            let histogram = try? JSONDecoder().decode(TrackHistogram.self, from: histogramData),
            histogram.version == TrackHistogram.version,
            histogram.checksum == metadata.checksum
        else {
            return nil
        }

        return histogram
    }

    func storeHistogram(_ histogram: TrackHistogram, for file: AudioFile) throws {
        let directory = directory(named: "histograms")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let hash = pathHash(for: file)
        let cacheFileName = "\(hash)-\(histogram.checksum).json"
        let stamp = sourceStamp(for: file)
        let metadata = HistogramMetadata(
            checksum: histogram.checksum,
            cacheFileName: cacheFileName,
            sourceFileSize: stamp?.fileSize,
            sourceModificationTime: stamp?.modificationTime
        )

        try JSONEncoder().encode(histogram).write(to: directory.appending(path: cacheFileName), options: [.atomic])
        try JSONEncoder().encode(metadata).write(to: directory.appending(path: "\(hash).meta.json"), options: [.atomic])

        let prefix = "\(hash)-"
        let siblings = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for sibling in siblings
        where sibling.lastPathComponent.hasPrefix(prefix) && sibling.lastPathComponent != cacheFileName {
            try? FileManager.default.removeItem(at: sibling)
        }
    }

    // MARK: - Beats

    func loadBeatRecord(for file: AudioFile) -> BeatRecord? {
        let url = directory(named: "beats").appending(path: "\(pathHash(for: file)).beats.json")

        guard
            let data = try? Data(contentsOf: url),
            let record = try? JSONDecoder().decode(BeatRecord.self, from: data),
            let stamp = sourceStamp(for: file),
            record.sourceFileSize == stamp.fileSize,
            record.sourceModificationTime == stamp.modificationTime
        else {
            return nil
        }

        if let beatMap = record.beatMap, beatMap.version != TrackBeatMap.version {
            return nil
        }

        return record
    }

    func storeBeatMap(_ beatMap: TrackBeatMap?, for file: AudioFile) throws {
        let directory = directory(named: "beats")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let stamp = sourceStamp(for: file)
        let record = BeatRecord(
            sourceFileSize: stamp?.fileSize,
            sourceModificationTime: stamp?.modificationTime,
            beatMap: beatMap
        )

        try JSONEncoder()
            .encode(record)
            .write(to: directory.appending(path: "\(pathHash(for: file)).beats.json"), options: [.atomic])
    }

    // MARK: - Kick envelope

    /// Layout: a `UInt32` little-endian header length, that many bytes of JSON header, then the
    /// samples as raw little-endian `Float32`. JSON for the whole thing would be roughly six times
    /// the size and far slower to parse — an envelope is ~100k values for a nine-minute track.
    func loadEnvelope(for file: AudioFile) -> CachedEnvelope? {
        let url = directory(named: "envelopes").appending(path: "\(pathHash(for: file)).env")

        guard
            let data = try? Data(contentsOf: url),
            data.count > MemoryLayout<UInt32>.size
        else {
            return nil
        }

        let headerLength = Int(data.prefix(MemoryLayout<UInt32>.size).withUnsafeBytes { bytes in
            UInt32(littleEndian: bytes.loadUnaligned(as: UInt32.self))
        })
        let headerStart = MemoryLayout<UInt32>.size
        let payloadStart = headerStart + headerLength

        guard
            headerLength > 0,
            data.count >= payloadStart,
            let header = try? JSONDecoder().decode(
                EnvelopeHeader.self,
                from: data.subdata(in: headerStart..<payloadStart)
            ),
            header.version == Self.envelopeVersion,
            let stamp = sourceStamp(for: file),
            header.sourceFileSize == stamp.fileSize,
            header.sourceModificationTime == stamp.modificationTime,
            data.count - payloadStart == header.sampleCount * MemoryLayout<Float>.size
        else {
            return nil
        }

        let samples = data.subdata(in: payloadStart..<data.count).withUnsafeBytes { bytes in
            (0..<header.sampleCount).map { index in
                Float(bitPattern: UInt32(littleEndian: bytes.loadUnaligned(
                    fromByteOffset: index * MemoryLayout<Float>.size,
                    as: UInt32.self
                )))
            }
        }

        return CachedEnvelope(
            samples: samples,
            framesPerSecond: header.framesPerSecond,
            duration: header.duration
        )
    }

    func storeEnvelope(_ decoded: DecodedTrack, for file: AudioFile) throws {
        let directory = directory(named: "envelopes")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let stamp = sourceStamp(for: file)
        let header = EnvelopeHeader(
            version: Self.envelopeVersion,
            framesPerSecond: decoded.framesPerSecond,
            duration: decoded.duration,
            sampleCount: decoded.kickEnvelope.count,
            checksum: decoded.checksum,
            sourceFileSize: stamp?.fileSize,
            sourceModificationTime: stamp?.modificationTime
        )

        let headerData = try JSONEncoder().encode(header)
        var data = Data()
        data.reserveCapacity(
            MemoryLayout<UInt32>.size + headerData.count + decoded.kickEnvelope.count * MemoryLayout<Float>.size
        )
        withUnsafeBytes(of: UInt32(headerData.count).littleEndian) { data.append(contentsOf: $0) }
        data.append(headerData)
        for sample in decoded.kickEnvelope {
            withUnsafeBytes(of: sample.bitPattern.littleEndian) { data.append(contentsOf: $0) }
        }

        try data.write(to: directory.appending(path: "\(pathHash(for: file)).env"), options: [.atomic])
    }

    // MARK: - Paths

    private func directory(named name: String) -> URL {
        mediaRootURL
            .appending(path: ".app", directoryHint: .isDirectory)
            .appending(path: name, directoryHint: .isDirectory)
    }

    /// Returns true when the directory had to be emptied because its version stamp was wrong.
    private func prepareDirectory(_ directory: URL, version: Int) throws -> Bool {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let versionURL = directory.appending(path: Self.versionFileName)
        if let data = try? Data(contentsOf: versionURL),
           let stamped = try? JSONDecoder().decode(CacheVersion.self, from: data),
           stamped.schemaVersion == version {
            return false
        }

        let contents = (try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for item in contents {
            try? fileManager.removeItem(at: item)
        }

        try JSONEncoder().encode(CacheVersion(schemaVersion: version)).write(to: versionURL, options: [.atomic])
        return !contents.isEmpty
    }

    private func sourceStamp(for file: AudioFile) -> SourceStamp? {
        // URL caches resource values, and an AudioFile's URL outlives every scan. Without the
        // flush a track that changed on disk keeps reporting its old size and date, and the stale
        // cache is served forever.
        var url = file.url
        url.removeAllCachedResourceValues()

        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else {
            return nil
        }

        return SourceStamp(
            fileSize: values.fileSize.map(Int64.init),
            modificationTime: values.contentModificationDate?.timeIntervalSinceReferenceDate
        )
    }

    private func pathHash(for file: AudioFile) -> String {
        SHA256.hash(data: Data(file.relativePath.utf8))
            .prefix(12)
            .map { String(format: "%02x", $0) }
            .joined()
    }
}
