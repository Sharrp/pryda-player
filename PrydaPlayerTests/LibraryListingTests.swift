import Testing

@testable import PrydaPlayer

import Foundation

struct LibraryListingTests {
    private func file(
        path: String,
        isReleased: Bool = false,
        duration: TimeInterval? = nil
    ) -> AudioFile {
        AudioFile.make(
            url: URL(fileURLWithPath: "/tmp/\(path)"),
            parserPath: path,
            parentFolder: "/" + URL(fileURLWithPath: path).deletingLastPathComponent().path,
            duration: duration,
            isMix: false,
            isReleased: isReleased
        )
    }

    private func folder(_ files: [AudioFile]) -> Folder {
        Folder(
            name: "Library",
            url: URL(fileURLWithPath: "/tmp"),
            subfolders: [],
            files: files
        )
    }

    @Test("Groups by source with newest episode first and tracks in number order")
    func groupsBySourceNewestFirst() {
        let listing = LibraryListing.make(
            folder: folder([
                file(path: "ER25/2 - Second.m4a"),
                file(path: "ER25/1 - First.m4a"),
                file(path: "ER28/1 - Later.m4a"),
                file(path: "Pryda - Choo.m4a")
            ]),
            filter: LibraryFilter(),
            grouping: .bySource
        )

        #expect(listing.sections.map(\.title) == ["ER28", "ER25", "Other"])
        #expect(listing.sections[1].files.map(\.trackNumber) == [1, 2])
        #expect(listing.sections.last?.files.map(\.titleName) == ["Choo"])
    }

    @Test("Uses episode numbers as the section index in source mode")
    func usesEpisodeNumbersAsIndex() {
        let listing = LibraryListing.make(
            folder: folder([
                file(path: "ER28/1 - Later.m4a"),
                file(path: "Pryda - Choo.m4a")
            ]),
            filter: LibraryFilter(),
            grouping: .bySource
        )

        #expect(listing.sections.map(\.indexLabel) == ["28", "O"])
    }

    @Test("Groups alphabetically with the symbol bucket last")
    func groupsAlphabeticallySymbolsLast() {
        let listing = LibraryListing.make(
            folder: folder([
                file(path: "Pryda - Choo.m4a"),
                file(path: "Pryda - 2Night.m4a"),
                file(path: "Pryda - Allein.m4a")
            ]),
            filter: LibraryFilter(),
            grouping: .alphabetical
        )

        #expect(listing.sections.map(\.title) == ["A", "C", "#"])
    }

    @Test("Ordered files respect the release filter")
    func orderedFilesRespectFilter() {
        let library = folder([
            file(path: "Pryda - Choo.m4a", isReleased: true),
            file(path: "ER28/1 - Later.m4a")
        ])

        let unreleased = LibraryListing.make(
            folder: library,
            filter: LibraryFilter(release: .unreleasedOnly),
            grouping: .bySource
        )

        #expect(unreleased.orderedFiles.map(\.titleName) == ["Later"])

        let released = LibraryListing.make(
            folder: library,
            filter: LibraryFilter(release: .releasedOnly),
            grouping: .bySource
        )

        #expect(released.orderedFiles.map(\.titleName) == ["Choo"])
    }
}
