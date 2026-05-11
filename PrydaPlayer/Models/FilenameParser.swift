import Foundation

struct FilenameParser {
    static func parse(path: String) -> ParsedFilename {
        let url = URL(fileURLWithPath: path)
        let filename = url.deletingPathExtension().lastPathComponent
        let parentEvent = eventName(from: url.deletingLastPathComponent().lastPathComponent)

        var workingName = filename.normalizedDashSpacing.trimmed
        var event = parentEvent
        var trackNumber: Int?

        if let eventNumbered = parseEventNumberedPrefix(from: workingName) {
            event = eventNumbered.event
            trackNumber = eventNumbered.trackNumber
            workingName = eventNumbered.remainder
        } else if let numbered = parseNumberedPrefix(from: workingName) {
            trackNumber = numbered.trackNumber
            workingName = numbered.remainder
        }

        if event == nil, let atSeparated = parseEventSuffix(from: workingName) {
            workingName = atSeparated.name
            event = atSeparated.event
        }

        let artistAndName = parseArtistAndName(from: workingName)

        return ParsedFilename(
            name: artistAndName.name,
            artist: artistAndName.artist,
            event: event,
            trackNumber: trackNumber
        )
    }

    private static func eventName(from component: String) -> String? {
        guard component.range(of: #"^[A-Za-z]{2}\d+$"#, options: .regularExpression) != nil else {
            return nil
        }
        return component
    }

    private static func parseEventNumberedPrefix(from value: String) -> (event: String, trackNumber: Int, remainder: String)? {
        guard let match = value.firstMatch(of: /^([A-Za-z]{2}\d+)[:\/](\d+)\s*-\s*(.+)$/) else {
            return nil
        }

        guard let trackNumber = Int(match.2) else {
            return nil
        }

        return (String(match.1), trackNumber, String(match.3).trimmed)
    }

    private static func parseNumberedPrefix(from value: String) -> (trackNumber: Int, remainder: String)? {
        guard let range = value.range(of: #"^\d+\s*-\s*.+"#, options: .regularExpression) else {
            return nil
        }

        let matched = String(value[range])
        let parts = matched.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard
            parts.count == 2,
            let trackNumber = Int(String(parts[0]).trimmed)
        else {
            return nil
        }

        return (trackNumber, String(parts[1]).trimmed)
    }

    private static func parseEventSuffix(from value: String) -> (name: String, event: String)? {
        let parts = value.components(separatedBy: " @ ")
        guard parts.count >= 2 else {
            return nil
        }

        let name = parts.dropLast().joined(separator: " @ ").trimmed
        let event = parts.last?.trimmed ?? ""
        guard !name.isEmpty, !event.isEmpty else {
            return nil
        }

        return (name, event)
    }

    private static func parseArtistAndName(from value: String) -> (artist: String?, name: String) {
        let parts = value.components(separatedBy: " - ")
        guard parts.count >= 2 else {
            return (nil, value.trimmed)
        }

        let artist = parts.dropLast().joined(separator: " - ").trimmed
        let name = (parts.last ?? value).trimmed
        return (artist.isEmpty ? nil : artist, name)
    }
}

struct ParsedFilename: Hashable, Sendable {
    let name: String
    let artist: String?
    let event: String?
    let trackNumber: Int?

    var displayName: String {
        guard let artist else {
            return name
        }
        return "\(artist) - \(name)"
    }

}

private extension String {
    var normalizedDashSpacing: String {
        replacingOccurrences(of: " – ", with: " - ")
            .replacingOccurrences(of: " — ", with: " - ")
    }

    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
