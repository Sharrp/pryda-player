import Foundation

struct Folder: Identifiable, Hashable, Sendable {
    let name: String
    let url: URL
    let subfolders: [Folder]
    let files: [AudioFile]

    var id: String { url.absoluteString }
    var fileCount: Int { files.count + subfolders.reduce(0) { $0 + $1.fileCount } }

    var allFiles: [AudioFile] {
        files + subfolders.flatMap(\.allFiles)
    }

    func file(withID fileID: String) -> AudioFile? {
        allFiles.first { $0.id == fileID }
    }
}
