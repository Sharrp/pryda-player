import Foundation
import Testing
@testable import PrydaPlayer

struct AudioFileDisplayTests {
    @Test("Displays artist and event separated by dot")
    func displaysArtistAndEvent() {
        let file = AudioFile(
            url: URL(fileURLWithPath: "/tmp/ER28/1 - ID.mp3"),
            relativePath: "ER28/1 - ID.mp3",
            filename: "1 - ID",
            displayName: "Eric Prydz - Epic Radio 28 ID",
            artistName: "Eric Prydz",
            titleName: "Epic Radio 28 ID",
            eventName: "ER28",
            trackNumber: 1,
            isMix: false,
            parentFolder: "/ER28",
            duration: nil
        )

        #expect(file.displayArtistEventName == "Eric Prydz • ER28/1")
    }

    @Test("Displays artist only without event")
    func displaysArtistOnlyWithoutEvent() {
        let file = AudioFile(
            url: URL(fileURLWithPath: "/tmp/On Off.m4a"),
            relativePath: "On Off.m4a",
            filename: "On Off",
            displayName: "Cirez D - On Off",
            artistName: "Cirez D",
            titleName: "On Off",
            eventName: nil,
            trackNumber: nil,
            isMix: false,
            parentFolder: "/",
            duration: nil
        )

        #expect(file.displayArtistEventName == "Cirez D")
    }

    @Test("Enriches scanned Epic Radio IDs")
    func enrichesScannedEpicRadioID() {
        let file = AudioFile.make(
            url: URL(fileURLWithPath: "/tmp/ER26/1 - ID.mp3"),
            parentFolder: "/ER26",
            duration: nil,
            isMix: false
        )

        #expect(file.titleName == "Epic Radio 26 ID")
        #expect(file.displayName == "Eric Prydz • ER26/1 - Epic Radio 26 ID")
        #expect(file.displayArtistEventName == "Eric Prydz • ER26/1")
    }

    @Test("Does not enrich from parent folder fallback")
    func doesNotEnrichFromParentFolderFallback() {
        let file = AudioFile.make(
            url: URL(fileURLWithPath: "/tmp/1 - ID.mp3"),
            parentFolder: "/ER26",
            duration: nil,
            isMix: false
        )

        #expect(file.titleName == "ID")
        #expect(file.displayArtistEventName == "Eric Prydz")
    }

    @Test("Enriches Epic Radio IDs from parser path")
    func enrichesEpicRadioIDFromParserPath() {
        let file = AudioFile.make(
            url: URL(fileURLWithPath: "/tmp/1 - ID.mp3"),
            parserPath: "ER26/1 - ID.mp3",
            parentFolder: "/ER26",
            duration: nil,
            isMix: false
        )

        #expect(file.titleName == "Epic Radio 26 ID")
        #expect(file.displayName == "Eric Prydz • ER26/1 - Epic Radio 26 ID")
        #expect(file.displayArtistEventName == "Eric Prydz • ER26/1")
    }

    @Test("Enriches flattened Epic Radio IDs")
    func enrichesFlattenedEpicRadioID() {
        let file = AudioFile.make(
            url: URL(fileURLWithPath: "/tmp/ER26:1 - ID.mp3"),
            parentFolder: "/",
            duration: nil,
            isMix: false
        )

        #expect(file.titleName == "Epic Radio 26 ID")
        #expect(file.displayName == "Eric Prydz • ER26/1 - Epic Radio 26 ID")
        #expect(file.displayArtistEventName == "Eric Prydz • ER26/1")
    }

    @Test("Displays default artist before Epic Radio event")
    func displaysDefaultArtistBeforeEpicRadioEvent() {
        let file = AudioFile.make(
            url: URL(fileURLWithPath: "/tmp/ER25/2 - Sonar Barca 2025.m4a"),
            parentFolder: "/ER25",
            duration: nil,
            isMix: false
        )

        #expect(file.titleName == "Sonar Barca 2025")
        #expect(file.displayName == "Eric Prydz • ER25/2 - Sonar Barca 2025")
        #expect(file.displayArtistEventName == "Eric Prydz • ER25/2")
    }

    @Test("Does not display event from parent folder fallback")
    func doesNotDisplayEventFromParentFolderFallback() {
        let file = AudioFile.make(
            url: URL(fileURLWithPath: "/tmp/2 - Sonar Barca 2025.m4a"),
            parentFolder: "/ER25",
            duration: nil,
            isMix: false
        )

        #expect(file.titleName == "Sonar Barca 2025")
        #expect(file.displayArtistEventName == "Eric Prydz")
    }

    @Test("Displays default artist before event from parser path")
    func displaysDefaultArtistBeforeParserPathEvent() {
        let file = AudioFile.make(
            url: URL(fileURLWithPath: "/tmp/2 - Sonar Barca 2025.m4a"),
            parserPath: "ER25/2 - Sonar Barca 2025.m4a",
            parentFolder: "/ER25",
            duration: nil,
            isMix: false
        )

        #expect(file.titleName == "Sonar Barca 2025")
        #expect(file.displayName == "Eric Prydz • ER25/2 - Sonar Barca 2025")
        #expect(file.displayArtistEventName == "Eric Prydz • ER25/2")
    }

    @Test("Finds playback context in nested folder")
    func findsPlaybackContextInNestedFolder() {
        let first = AudioFile.make(
            url: URL(fileURLWithPath: "/tmp/Pryda/1 - First.mp3"),
            parserPath: "Pryda/1 - First.mp3",
            parentFolder: "/Pryda",
            duration: nil,
            isMix: false
        )
        let second = AudioFile.make(
            url: URL(fileURLWithPath: "/tmp/Pryda/2 - Second.mp3"),
            parserPath: "Pryda/2 - Second.mp3",
            parentFolder: "/Pryda",
            duration: nil,
            isMix: false
        )
        let folder = Folder(
            name: "Library",
            url: URL(fileURLWithPath: "/tmp"),
            subfolders: [
                Folder(
                    name: "Pryda",
                    url: URL(fileURLWithPath: "/tmp/Pryda"),
                    subfolders: [],
                    files: [second, first]
                )
            ],
            files: []
        )

        let context = folder.playbackContext(forFileID: second.id)

        #expect(context?.file == second)
        #expect(context?.folderFiles == [first, second])
    }

    @MainActor
    @Test("Saves playback launch session")
    func savesPlaybackLaunchSession() {
        let suiteName = "PlaybackSessionStoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer {
            defaults.removePersistentDomain(forName: suiteName)
        }

        let store = PlaybackSessionStore(defaults: defaults)
        store.saveShuffleEnabled(true)
        store.saveCurrentFileID("file-id")
        store.saveCurrentPlaybackPosition(123.4)
        store.saveNowPlayingPresented(true)

        #expect(store.snapshot == PlaybackSessionSnapshot(
            shuffleEnabled: true,
            currentFileID: "file-id",
            currentPlaybackPosition: 123.4,
            isNowPlayingPresented: true
        ))
    }
}
