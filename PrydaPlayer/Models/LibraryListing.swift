import Foundation

enum LibraryGrouping: String, CaseIterable, Identifiable, Sendable {
    case alphabetical
    case bySource

    var id: String { rawValue }

    var label: String {
        switch self {
        case .alphabetical: "By name"
        case .bySource: "By episode"
        }
    }
}

struct LibrarySection: Identifiable, Equatable, Sendable {
    let title: String
    let indexLabel: String
    let files: [AudioFile]

    var id: String { title }
}

/// Single source of truth for how the library is ordered on screen.
/// Playback queues are built from `orderedFiles` so the queue always matches what the list shows.
struct LibraryListing: Equatable, Sendable {
    let sections: [LibrarySection]

    var orderedFiles: [AudioFile] {
        sections.flatMap(\.files)
    }

    var isEmpty: Bool {
        sections.isEmpty
    }

    static let otherSectionTitle = "Other"

    static func make(folder: Folder?, filter: LibraryFilter, grouping: LibraryGrouping) -> LibraryListing {
        guard let folder else {
            return LibraryListing(sections: [])
        }

        let files = filter.apply(to: folder.allFiles)
        switch grouping {
        case .alphabetical:
            return LibraryListing(sections: alphabeticalSections(from: files))
        case .bySource:
            return LibraryListing(sections: sourceSections(from: files))
        }
    }

    // MARK: - Alphabetical

    private static func alphabeticalSections(from files: [AudioFile]) -> [LibrarySection] {
        Dictionary(grouping: files, by: initialLetter)
            .map { letter, files in
                LibrarySection(title: letter, indexLabel: letter, files: files.sortedByTitle)
            }
            .sorted { lhs, rhs in
                if lhs.title == "#" || rhs.title == "#" {
                    return rhs.title == "#"
                }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
    }

    private static func initialLetter(for file: AudioFile) -> String {
        guard let firstScalar = file.titleName.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.first else {
            return "#"
        }

        let firstCharacter = String(firstScalar).uppercased()
        guard firstCharacter.range(of: #"^[A-Z]$"#, options: .regularExpression) != nil else {
            return "#"
        }

        return firstCharacter
    }

    // MARK: - By source

    private static func sourceSections(from files: [AudioFile]) -> [LibrarySection] {
        Dictionary(grouping: files, by: { $0.eventName ?? otherSectionTitle })
            .map { source, files in
                LibrarySection(
                    title: source,
                    indexLabel: indexLabel(forSource: source),
                    files: files.sortedByTrackNumber
                )
            }
            .sorted(by: sourceOrdering)
    }

    /// Numbered sources first, newest number at the top, clustered by their letter prefix.
    /// Free-text sources (festivals, venues) follow alphabetically, and `Other` always sinks to the bottom.
    private static func sourceOrdering(_ lhs: LibrarySection, _ rhs: LibrarySection) -> Bool {
        if lhs.title == otherSectionTitle || rhs.title == otherSectionTitle {
            return rhs.title == otherSectionTitle
        }

        switch (numberedSource(from: lhs.title), numberedSource(from: rhs.title)) {
        case let (lhsSource?, rhsSource?):
            if lhsSource.prefix != rhsSource.prefix {
                return lhsSource.prefix.localizedCaseInsensitiveCompare(rhsSource.prefix) == .orderedAscending
            }
            return lhsSource.number > rhsSource.number
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        case (nil, nil):
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }
    }

    private static func numberedSource(from source: String) -> (prefix: String, number: Int)? {
        guard let match = source.firstMatch(of: /^([A-Za-z]+)\s*(\d+)$/), let number = Int(match.2) else {
            return nil
        }

        return (String(match.1).uppercased(), number)
    }

    private static func indexLabel(forSource source: String) -> String {
        if let numbered = numberedSource(from: source) {
            return String(numbered.number)
        }

        guard let firstScalar = source.unicodeScalars.first else {
            return "#"
        }

        return String(firstScalar).uppercased()
    }
}

private extension Array where Element == AudioFile {
    var sortedByTitle: [AudioFile] {
        sorted {
            let titleComparison = $0.titleName.localizedCaseInsensitiveCompare($1.titleName)
            if titleComparison != .orderedSame {
                return titleComparison == .orderedAscending
            }
            return $0.displayArtistEventName.localizedCaseInsensitiveCompare($1.displayArtistEventName) == .orderedAscending
        }
    }

    /// Lowest track number at the top; unnumbered tracks fall to the end of the section.
    var sortedByTrackNumber: [AudioFile] {
        sorted {
            switch ($0.trackNumber, $1.trackNumber) {
            case let (lhsNumber?, rhsNumber?):
                if lhsNumber != rhsNumber {
                    return lhsNumber < rhsNumber
                }
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                break
            }

            return $0.titleName.localizedCaseInsensitiveCompare($1.titleName) == .orderedAscending
        }
    }
}
