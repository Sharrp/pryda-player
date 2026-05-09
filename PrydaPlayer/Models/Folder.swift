import Foundation

struct Folder: Identifiable, Hashable, Sendable {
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
        files.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }
}
