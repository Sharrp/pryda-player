import AVFoundation
import Foundation
import Observation
import OSLog
import UIKit

@MainActor
@Observable
final class FileScanner {
    var rootFolder: Folder?
    var isScanning = false
    var lastErrorMessage: String?
    var cachedCoverArtURL: URL?

    func scanSelectedFolder(using folderAccess: FolderAccess) async {
        guard let folderURL = folderAccess.selectedFolderURL else {
            AppLogger.fileScanner.info("Scan skipped because no folder is selected")
            rootFolder = nil
            cachedCoverArtURL = nil
            return
        }

        AppLogger.fileScanner.info("Starting library scan for folder: \(folderURL.path(percentEncoded: false), privacy: .public)")
        isScanning = true
        defer { isScanning = false }

        do {
            let manifest = ReleasedManifest.load(libraryRoot: folderURL)
            let folder = try await scanFolder(at: folderURL, relativeTo: folderURL, manifest: manifest)
            rootFolder = folder
            cachedCoverArtURL = try await cacheCoverArtIfNeeded(in: folderURL)
            lastErrorMessage = nil
            AppLogger.fileScanner.info("Scan completed. Root folder: \(folder.name, privacy: .public), total files: \(folder.fileCount, privacy: .public)")
        } catch {
            lastErrorMessage = error.localizedDescription
            AppLogger.fileScanner.error("Scan failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func scanFolder(at folderURL: URL, relativeTo rootURL: URL, manifest: ReleasedManifest) async throws -> Folder {
        try requestDownloadIfNeeded(for: folderURL)

        let keys: Set<URLResourceKey> = [
            .isDirectoryKey,
            .isRegularFileKey,
            .nameKey,
            .fileSizeKey,
            .isUbiquitousItemKey,
            .ubiquitousItemDownloadingStatusKey
        ]

        let contents = try FileManager.default.contentsOfDirectory(
            at: folderURL,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        )
        AppLogger.fileScanner.debug("Scanning folder node: \(folderURL.path(percentEncoded: false), privacy: .public), entries: \(contents.count, privacy: .public)")

        var subfolderURLs: [URL] = []
        var audioURLs: [URL] = []
        for url in contents {
            let values = try url.resourceValues(forKeys: keys)
            if values.isDirectory == true {
                subfolderURLs.append(url)
            } else if values.isRegularFile == true {
                let ext = url.pathExtension.lowercased()
                if ext == "m4a" || ext == "mp3" {
                    audioURLs.append(url)
                }
            }
        }

        var folders: [Folder] = []
        for subURL in subfolderURLs {
            let scanned = try await scanFolder(at: subURL, relativeTo: rootURL, manifest: manifest)
            folders.append(scanned)
        }

        for url in audioURLs {
            try requestDownloadIfNeeded(for: url)
        }

        let durations = try await withThrowingTaskGroup(of: (URL, TimeInterval?).self) { group -> [URL: TimeInterval?] in
            for url in audioURLs {
                group.addTask {
                    let duration = try await Self.durationForFile(at: url)
                    return (url, duration)
                }
            }
            var result: [URL: TimeInterval?] = [:]
            for try await (url, duration) in group {
                result[url] = duration
            }
            return result
        }

        var files: [AudioFile] = []
        for url in audioURLs {
            let duration = durations[url] ?? nil
            let parserPath = relativePath(for: url, relativeTo: rootURL)
            let relativeParent = parentPath(from: parserPath)
            let pathComponents = url.pathComponents.map { $0.lowercased() }
            let isMix = pathComponents.contains("mixes") || (duration ?? 0) > 20 * 60

            let scanned = AudioFile.make(
                url: url,
                parserPath: parserPath,
                parentFolder: relativeParent,
                duration: duration,
                isMix: isMix
            )
            let file = scanned.setting(
                isReleased: manifest.isReleased(artist: scanned.artistName, title: scanned.titleName)
            )
            files.append(file)
            AppLogger.fileScanner.debug("Discovered audio file: \(file.displayName, privacy: .public), mix: \(file.isMix, privacy: .public), duration: \(Int(duration ?? 0), privacy: .public)s")
        }

        return Folder(
            name: folderURL == rootURL ? folderURL.lastPathComponent : folderURL.lastPathComponent,
            url: folderURL,
            subfolders: folders.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending },
            files: files.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
        )
    }

    private func relativePath(for url: URL, relativeTo rootURL: URL) -> String {
        let filePath = url.standardizedFileURL.path(percentEncoded: false)
        let rootPath = rootURL.standardizedFileURL.path(percentEncoded: false)

        guard filePath.hasPrefix(rootPath + "/") else {
            return url.lastPathComponent
        }

        return String(filePath.dropFirst(rootPath.count + 1))
    }

    private func parentPath(from parserPath: String) -> String {
        let parent = URL(fileURLWithPath: parserPath)
            .deletingLastPathComponent()
            .path(percentEncoded: false)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        return parent.isEmpty ? "/" : "/" + parent
    }

    private nonisolated static func durationForFile(at url: URL) async throws -> TimeInterval? {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        let seconds = duration.seconds
        guard seconds.isFinite, seconds > 0 else {
            return nil
        }
        return seconds
    }

    private func requestDownloadIfNeeded(for url: URL) throws {
        let keys: Set<URLResourceKey> = [
            .isUbiquitousItemKey,
            .ubiquitousItemDownloadingStatusKey
        ]

        let values = try url.resourceValues(forKeys: keys)
        guard values.isUbiquitousItem == true else {
            return
        }

        if values.ubiquitousItemDownloadingStatus != .current {
            AppLogger.fileScanner.info("Requesting iCloud download for: \(url.lastPathComponent, privacy: .public)")
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        }
    }

    private func cacheCoverArtIfNeeded(in rootURL: URL) async throws -> URL? {
        let candidates = ["cover.jpg", "cover.jpeg", "cover.png"]
        let fileManager = FileManager.default

        guard let sourceURL = candidates
            .map({ rootURL.appending(path: $0) })
            .first(where: { fileManager.fileExists(atPath: $0.path) }) else {
            AppLogger.fileScanner.info("No root cover art found in selected folder")
            return nil
        }

        let cacheDirectory = try coverCacheDirectory()
        let destinationURL = cacheDirectory.appending(path: "root-cover.jpg")

        if fileManager.fileExists(atPath: destinationURL.path) {
            let sourceDate = try? sourceURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            let destinationDate = try? destinationURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            if sourceDate == destinationDate {
                AppLogger.fileScanner.info("Using cached cover art")
                return destinationURL
            }
        }

        try requestDownloadIfNeeded(for: sourceURL)

        guard let image = UIImage(contentsOfFile: sourceURL.path) else {
            AppLogger.fileScanner.error("Cover art file exists but UIImage could not load it")
            return nil
        }

        let resized = renderSquareImage(from: image, length: 600)
        guard let data = resized.jpegData(compressionQuality: 0.88) else {
            return nil
        }

        try data.write(to: destinationURL, options: [.atomic])
        AppLogger.fileScanner.info("Cached cover art from: \(sourceURL.lastPathComponent, privacy: .public)")

        if let sourceDate = try? sourceURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate {
            try? fileManager.setAttributes([.modificationDate: sourceDate], ofItemAtPath: destinationURL.path)
        }

        return destinationURL
    }

    private func renderSquareImage(from image: UIImage, length: CGFloat) -> UIImage {
        let originalSize = image.size
        let square = min(originalSize.width, originalSize.height)
        let cropOrigin = CGPoint(
            x: (originalSize.width - square) / 2,
            y: (originalSize.height - square) / 2
        )
        let cropRect = CGRect(origin: cropOrigin, size: CGSize(width: square, height: square))

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1

        return UIGraphicsImageRenderer(size: CGSize(width: length, height: length), format: format).image { _ in
            image.draw(in: CGRect(x: -cropRect.origin.x * (length / square),
                                  y: -cropRect.origin.y * (length / square),
                                  width: originalSize.width * (length / square),
                                  height: originalSize.height * (length / square)))
        }
    }

    private func coverCacheDirectory() throws -> URL {
        let base = try FileManager.default.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let directory = base.appending(path: "CoverCache", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
