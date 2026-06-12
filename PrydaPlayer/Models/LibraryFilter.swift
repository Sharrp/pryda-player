import Foundation

struct LibraryFilter: Equatable, Sendable {
    enum Release: String, CaseIterable, Identifiable, Sendable {
        case all
        case releasedOnly
        case unreleasedOnly

        var id: String { rawValue }
        var label: String {
            switch self {
            case .all: "All"
            case .releasedOnly: "Released"
            case .unreleasedOnly: "Unreleased"
            }
        }
    }

    var release: Release = .all

    var isActive: Bool {
        release != .all
    }

    func matches(_ file: AudioFile) -> Bool {
        switch release {
        case .all: true
        case .releasedOnly: file.isReleased
        case .unreleasedOnly: !file.isReleased
        }
    }

    func apply(to files: [AudioFile]) -> [AudioFile] {
        guard isActive else { return files }
        return files.filter(matches)
    }
}
