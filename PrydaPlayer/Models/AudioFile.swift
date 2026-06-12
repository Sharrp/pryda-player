import Foundation

struct AudioFile: Identifiable, Hashable, Sendable {
    let url: URL
    let relativePath: String
    let filename: String
    let displayName: String
    let artistName: String?
    let titleName: String
    let eventName: String?
    let trackNumber: Int?
    let isMix: Bool
    let parentFolder: String
    let duration: TimeInterval?
    let isReleased: Bool

    init(
        url: URL,
        relativePath: String,
        filename: String,
        displayName: String,
        artistName: String?,
        titleName: String,
        eventName: String?,
        trackNumber: Int?,
        isMix: Bool,
        parentFolder: String,
        duration: TimeInterval?,
        isReleased: Bool = false
    ) {
        self.url = url
        self.relativePath = relativePath
        self.filename = filename
        self.displayName = displayName
        self.artistName = artistName
        self.titleName = titleName
        self.eventName = eventName
        self.trackNumber = trackNumber
        self.isMix = isMix
        self.parentFolder = parentFolder
        self.duration = duration
        self.isReleased = isReleased
    }

    var id: String { url.absoluteString }
    var displayArtistName: String { artistName ?? "Eric Prydz" }
    var displayEventName: String? {
        Self.formattedEventName(eventName, trackNumber: trackNumber)
    }

    var displayArtistEventName: String {
        [displayArtistName, displayEventName]
            .compactMap { $0 }
            .joined(separator: " • ")
    }

    static func make(
        url: URL,
        parserPath: String? = nil,
        parentFolder: String,
        duration: TimeInterval?,
        isMix: Bool,
        isReleased: Bool = false
    ) -> AudioFile {
        let filename = url.deletingPathExtension().lastPathComponent
        let sourcePath = parserPath ?? url.path(percentEncoded: false)
        let parsed = FilenameEnricher.enrich(FilenameParser.parse(path: sourcePath))

        return AudioFile(
            url: url,
            relativePath: parserPath ?? url.lastPathComponent,
            filename: filename,
            displayName: displayName(for: parsed),
            artistName: parsed.artist,
            titleName: parsed.name,
            eventName: parsed.event,
            trackNumber: parsed.trackNumber,
            isMix: isMix,
            parentFolder: parentFolder,
            duration: duration,
            isReleased: isReleased
        )
    }

    func setting(isReleased flag: Bool) -> AudioFile {
        AudioFile(
            url: url,
            relativePath: relativePath,
            filename: filename,
            displayName: displayName,
            artistName: artistName,
            titleName: titleName,
            eventName: eventName,
            trackNumber: trackNumber,
            isMix: isMix,
            parentFolder: parentFolder,
            duration: duration,
            isReleased: flag
        )
    }

    private static func displayName(for parsed: ParsedFilename) -> String {
        let artistName = parsed.artist ?? "Eric Prydz"
        guard let eventName = formattedEventName(parsed.event, trackNumber: parsed.trackNumber) else {
            return parsed.displayName
        }

        return "\(artistName) • \(eventName) - \(parsed.name)"
    }

    private static func formattedEventName(_ eventName: String?, trackNumber: Int?) -> String? {
        guard let eventName, !eventName.isEmpty else {
            return nil
        }

        guard let trackNumber, eventName.range(of: #"^ER\d+$"#, options: [.caseInsensitive, .regularExpression]) != nil else {
            return eventName
        }

        return "\(eventName)/\(trackNumber)"
    }
}
