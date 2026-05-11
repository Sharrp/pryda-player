struct FilenameEnricher {
    static func enrich(_ parsed: ParsedFilename) -> ParsedFilename {
        let name = enrichedName(for: parsed)

        return ParsedFilename(
            name: name,
            artist: parsed.artist ?? "Eric Prydz",
            event: parsed.event,
            trackNumber: parsed.trackNumber
        )
    }

    private static func enrichedName(for parsed: ParsedFilename) -> String {
        guard
            let episodeNumber = epicRadioEpisodeNumber(from: parsed.event),
            let idNumber = idNumber(from: parsed.name)
        else {
            return parsed.name
        }

        return "Epic Radio \(episodeNumber) ID\(idNumber)"
    }

    private static func epicRadioEpisodeNumber(from event: String?) -> Int? {
        guard
            let event,
            let match = event.range(of: #"^ER\d+$"#, options: [.caseInsensitive, .regularExpression])
        else {
            return nil
        }

        return Int(event[match].dropFirst(2))
    }

    private static func idNumber(from name: String) -> String? {
        guard
            let match = name.range(of: #"^ID\d*$"#, options: [.caseInsensitive, .regularExpression])
        else {
            return nil
        }

        return name[match].dropFirst(2).isEmpty ? "" : String(name[match].dropFirst(2))
    }
}
