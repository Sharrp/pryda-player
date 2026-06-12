import Foundation

struct Folder: Identifiable, Hashable, Sendable {
    struct PlaybackContext: Equatable, Sendable {
        let file: AudioFile
        let folderFiles: [AudioFile]
    }

    let name: String
    let url: URL
    let subfolders: [Folder]
    let files: [AudioFile]

    var id: String { url.absoluteString }
    var fileCount: Int { files.count + subfolders.reduce(0) { $0 + $1.fileCount } }

    var sortedSubfolders: [Folder] {
        subfolders.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var sortedFiles: [AudioFile] {
        files.sorted {
            let titleComparison = $0.titleName.localizedCaseInsensitiveCompare($1.titleName)
            if titleComparison != .orderedSame {
                return titleComparison == .orderedAscending
            }

            return $0.displayArtistEventName.localizedCaseInsensitiveCompare($1.displayArtistEventName) == .orderedAscending
        }
    }

    var allFiles: [AudioFile] {
        files + subfolders.flatMap(\.allFiles)
    }

    var allSortedFiles: [AudioFile] {
        allFiles.sorted {
            let titleComparison = $0.titleName.localizedCaseInsensitiveCompare($1.titleName)
            if titleComparison != .orderedSame {
                return titleComparison == .orderedAscending
            }
            return $0.displayArtistEventName.localizedCaseInsensitiveCompare($1.displayArtistEventName) == .orderedAscending
        }
    }

    func playbackContext(forFileID fileID: String) -> PlaybackContext? {
        if let file = sortedFiles.first(where: { $0.id == fileID }) {
            return PlaybackContext(file: file, folderFiles: sortedFiles)
        }

        for subfolder in sortedSubfolders {
            if let context = subfolder.playbackContext(forFileID: fileID) {
                return context
            }
        }

        return nil
    }
}
