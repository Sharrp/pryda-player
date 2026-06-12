import Foundation

struct ReleasedManifest: Sendable, Equatable {
    static let filename = "released.txt"
    static let empty = ReleasedManifest(entries: [])

    struct Key: Hashable, Sendable {
        let artist: String
        let title: String
    }

    private let entries: Set<Key>

    init(entries: Set<Key>) {
        self.entries = entries
    }

    static func load(libraryRoot: URL) -> ReleasedManifest {
        let manifestURL = libraryRoot.appending(path: filename)
        guard let content = try? String(contentsOf: manifestURL, encoding: .utf8) else {
            return .empty
        }
        return parse(content)
    }

    static func parse(_ content: String) -> ReleasedManifest {
        var entries: Set<Key> = []
        var currentArtist: String?

        for rawLine in content.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline }) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else {
                continue
            }

            if line.hasPrefix("#") {
                let artist = line.dropFirst().trimmingCharacters(in: .whitespaces)
                currentArtist = artist.isEmpty ? nil : artist
                continue
            }

            guard let artist = currentArtist else {
                continue
            }

            entries.insert(Key(artist: artist.lowercased(), title: line.lowercased()))
        }

        return ReleasedManifest(entries: entries)
    }

    func isReleased(artist: String?, title: String) -> Bool {
        guard let artist, !artist.isEmpty else {
            return false
        }
        return entries.contains(Key(artist: artist.lowercased(), title: title.lowercased()))
    }
}
