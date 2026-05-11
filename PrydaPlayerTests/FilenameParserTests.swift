import Testing
@testable import PrydaPlayer

struct FilenameParserTests {
    @Test(
        "Extracts filename metadata",
        arguments: [
            FilenameParseExpectation(
                path: "ER26/11 - Rockwell – Somebody's Watching Me (Eric Prydz & Anyma remix).mp3",
                name: "Somebody's Watching Me (Eric Prydz & Anyma remix)",
                artist: "Rockwell",
                event: "ER26",
                trackNumber: 11
            ),
            FilenameParseExpectation(
                path: "ER26/1 - ID.mp3",
                name: "ID",
                artist: nil,
                event: "ER26",
                trackNumber: 1
            ),
            FilenameParseExpectation(
                path: "ER26:1 - ID.mp3",
                name: "ID",
                artist: nil,
                event: "ER26",
                trackNumber: 1
            ),
            FilenameParseExpectation(
                path: "ER25:3 - Exit 2025.m4a",
                name: "Exit 2025",
                artist: nil,
                event: "ER25",
                trackNumber: 3
            ),
            FilenameParseExpectation(
                path: "Cirez D – On Off (Pryda Remix).m4a",
                name: "On Off (Pryda Remix)",
                artist: "Cirez D",
                event: nil,
                trackNumber: nil
            ),
            FilenameParseExpectation(
                path: "ER28/07 - HOLO Ultra 2023 ID2.m4a",
                name: "HOLO Ultra 2023 ID2",
                artist: nil,
                event: "ER28",
                trackNumber: 7
            ),
            FilenameParseExpectation(
                path: "Escape 2018 Intro @ 20 Years of Pryda, Concourse.m4a",
                name: "Escape 2018 Intro",
                artist: nil,
                event: "20 Years of Pryda, Concourse",
                trackNumber: nil
            ),
            FilenameParseExpectation(
                path: "Ushuaia 2023 ID.mp3",
                name: "Ushuaia 2023 ID",
                artist: nil,
                event: nil,
                trackNumber: nil
            )
        ]
    )
    func parsesFilenameMetadata(expectation: FilenameParseExpectation) {
        let parsed = FilenameParser.parse(path: expectation.path)

        #expect(parsed.name == expectation.name)
        #expect(parsed.artist == expectation.artist)
        #expect(parsed.event == expectation.event)
        #expect(parsed.trackNumber == expectation.trackNumber)
    }

    @Test(
        "Enriches parsed filename metadata",
        arguments: [
            FilenameEnrichmentExpectation(
                parsed: ParsedFilename(name: "ID", artist: nil, event: "ER26", trackNumber: 1),
                name: "Epic Radio 26 ID",
                artist: "Eric Prydz"
            ),
            FilenameEnrichmentExpectation(
                parsed: ParsedFilename(name: "ID1", artist: nil, event: "ER26", trackNumber: 2),
                name: "Epic Radio 26 ID1",
                artist: "Eric Prydz"
            ),
            FilenameEnrichmentExpectation(
                parsed: ParsedFilename(name: "ID2", artist: nil, event: "ER28", trackNumber: 7),
                name: "Epic Radio 28 ID2",
                artist: "Eric Prydz"
            ),
            FilenameEnrichmentExpectation(
                parsed: ParsedFilename(name: "On Off (Pryda Remix)", artist: "Cirez D", event: nil, trackNumber: nil),
                name: "On Off (Pryda Remix)",
                artist: "Cirez D"
            ),
            FilenameEnrichmentExpectation(
                parsed: ParsedFilename(name: "Ushuaia 2023 ID", artist: nil, event: nil, trackNumber: nil),
                name: "Ushuaia 2023 ID",
                artist: "Eric Prydz"
            )
        ]
    )
    func enrichesParsedFilenameMetadata(expectation: FilenameEnrichmentExpectation) {
        let enriched = FilenameEnricher.enrich(expectation.parsed)

        #expect(enriched.name == expectation.name)
        #expect(enriched.artist == expectation.artist)
        #expect(enriched.event == expectation.parsed.event)
        #expect(enriched.trackNumber == expectation.parsed.trackNumber)
    }
}

struct FilenameParseExpectation {
    let path: String
    let name: String
    let artist: String?
    let event: String?
    let trackNumber: Int?
}

struct FilenameEnrichmentExpectation {
    let parsed: ParsedFilename
    let name: String
    let artist: String
}
