import Foundation

struct AudioFile: Identifiable, Hashable, Sendable {
    let url: URL
    let filename: String
    let displayName: String
    let artistName: String?
    let titleName: String
    let isMix: Bool
    let parentFolder: String
    let duration: TimeInterval?

    var id: String { url.absoluteString }
    var displayArtistName: String { artistName ?? "Eric Prydz" }

    static func make(url: URL, parentFolder: String, duration: TimeInterval?, isMix: Bool) -> AudioFile {
        let filename = url.deletingPathExtension().lastPathComponent
        let parsed = parseDisplayName(filename: filename)

        return AudioFile(
            url: url,
            filename: filename,
            displayName: parsed.displayName,
            artistName: parsed.artist,
            titleName: parsed.title,
            isMix: isMix,
            parentFolder: parentFolder,
            duration: duration
        )
    }

    private static func parseDisplayName(filename: String) -> ParsedDisplayName {
        let normalizedFilename = filename.replacingOccurrences(of: " – ", with: " - ")

        let numberedPrefixPattern = #"^([A-Za-z]{2}\d+\/\d+|\d+)\s*-\s*(.+)$"#
        if let match = normalizedFilename.range(of: numberedPrefixPattern, options: .regularExpression) {
            let fullMatch = String(normalizedFilename[match])
            let stripped = fullMatch.replacingOccurrences(
                of: #"^([A-Za-z]{2}\d+\/\d+|\d+)\s*-\s*"#,
                with: "",
                options: .regularExpression
            )
            return parseArtistAndTitle(from: stripped)
        }

        return parseArtistAndTitle(from: normalizedFilename)
    }

    private static func parseArtistAndTitle(from value: String) -> ParsedDisplayName {
        let parts = value.components(separatedBy: " - ")
        if parts.count >= 2 {
            let artist = parts.dropLast().joined(separator: " - ").trimmingCharacters(in: .whitespacesAndNewlines)
            let title = parts.last?.trimmingCharacters(in: .whitespacesAndNewlines) ?? value
            return ParsedDisplayName(
                displayName: "\(artist) - \(title)",
                artist: artist.isEmpty ? nil : artist,
                title: title
            )
        }

        return ParsedDisplayName(displayName: value, artist: nil, title: value)
    }
}

private struct ParsedDisplayName {
    let displayName: String
    let artist: String?
    let title: String
}
