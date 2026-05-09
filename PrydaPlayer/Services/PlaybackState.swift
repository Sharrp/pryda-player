import Foundation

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
