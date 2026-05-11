import Foundation

struct PlaybackSessionSnapshot: Equatable {
    var shuffleEnabled: Bool
    var currentFileID: String?
    var currentPlaybackPosition: TimeInterval
    var isNowPlayingPresented: Bool
}

@MainActor
struct PlaybackSessionStore {
    private enum Keys {
        static let shuffleEnabled = "PlaybackSession.shuffleEnabled"
        static let currentFileID = "PlaybackSession.currentFileID"
        static let currentPlaybackPosition = "PlaybackSession.currentPlaybackPosition"
        static let isNowPlayingPresented = "PlaybackSession.isNowPlayingPresented"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var snapshot: PlaybackSessionSnapshot {
        PlaybackSessionSnapshot(
            shuffleEnabled: defaults.bool(forKey: Keys.shuffleEnabled),
            currentFileID: defaults.string(forKey: Keys.currentFileID),
            currentPlaybackPosition: defaults.double(forKey: Keys.currentPlaybackPosition),
            isNowPlayingPresented: defaults.bool(forKey: Keys.isNowPlayingPresented)
        )
    }

    func saveShuffleEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Keys.shuffleEnabled)
    }

    func saveCurrentFileID(_ fileID: String) {
        defaults.set(fileID, forKey: Keys.currentFileID)
    }

    func saveCurrentPlaybackPosition(_ position: TimeInterval) {
        defaults.set(max(0, position), forKey: Keys.currentPlaybackPosition)
    }

    func saveNowPlayingPresented(_ isPresented: Bool) {
        defaults.set(isPresented, forKey: Keys.isNowPlayingPresented)
    }
}

actor PlaybackStateStore {
    private struct SavedState: Codable {
        var positions: [String: TimeInterval] = [:]
    }

    private let fileURL: URL
    private var savedState = SavedState()
    private var didLoad = false

    init(filename: String = "playback-state.json") {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        fileURL = documentsDirectory.appending(path: filename)
    }

    func position(for file: AudioFile) async -> TimeInterval {
        await loadIfNeeded()
        return savedState.positions[file.id] ?? 0
    }

    func save(position: TimeInterval, for file: AudioFile) async {
        await loadIfNeeded()
        savedState.positions[file.id] = max(0, position)
        persist()
    }

    private func loadIfNeeded() async {
        guard !didLoad else {
            return
        }

        defer { didLoad = true }

        guard let data = try? Data(contentsOf: fileURL) else {
            return
        }

        savedState = (try? JSONDecoder().decode(SavedState.self, from: data)) ?? SavedState()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(savedState) else {
            return
        }

        try? data.write(to: fileURL, options: [.atomic])
    }
}
