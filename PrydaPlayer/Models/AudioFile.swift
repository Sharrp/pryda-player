import Foundation

struct AudioFile: Identifiable, Hashable, Sendable {
    let url: URL
    let filename: String
    let displayName: String
    let artistName: String?
    let titleName: String
    let eventName: String?
    let trackNumber: Int?
    let isMix: Bool
    let parentFolder: String
    let duration: TimeInterval?

    var id: String { url.absoluteString }
    var displayArtistName: String { artistName ?? "Eric Prydz" }

    static func make(url: URL, parentFolder: String, duration: TimeInterval?, isMix: Bool) -> AudioFile {
        let filename = url.deletingPathExtension().lastPathComponent
        let parsed = FilenameEnricher.enrich(FilenameParser.parse(path: url.path(percentEncoded: false)))

        return AudioFile(
            url: url,
            filename: filename,
            displayName: parsed.displayName,
            artistName: parsed.artist,
            titleName: parsed.name,
            eventName: parsed.event,
            trackNumber: parsed.trackNumber,
            isMix: isMix,
            parentFolder: parentFolder,
            duration: duration
        )
    }
}
