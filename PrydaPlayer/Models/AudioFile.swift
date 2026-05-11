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
    var displayEventName: String? {
        guard let eventName, !eventName.isEmpty else {
            return nil
        }

        guard let trackNumber, eventName.range(of: #"^ER\d+$"#, options: [.caseInsensitive, .regularExpression]) != nil else {
            return eventName
        }

        return "\(eventName)/\(trackNumber)"
    }

    var displayArtistEventName: String {
        guard let displayEventName else {
            return displayArtistName
        }

        return "\(displayArtistName) • \(displayEventName)"
    }

    static func make(
        url: URL,
        parserPath: String? = nil,
        parentFolder: String,
        duration: TimeInterval?,
        isMix: Bool
    ) -> AudioFile {
        let filename = url.deletingPathExtension().lastPathComponent
        let parsed = FilenameEnricher.enrich(FilenameParser.parse(path: parserPath ?? url.path(percentEncoded: false)))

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
