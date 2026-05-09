import Observation
import OSLog
import SwiftUI
import UIKit
import UniformTypeIdentifiers

@MainActor
@Observable
final class FolderAccess {
    private enum Keys {
        static let bookmark = "selectedFolderBookmark"
    }

    var selectedFolderURL: URL?
    var bookmarkInvalidated = false
    var lastErrorMessage: String?

    private var isAccessingSelectedFolder = false

    init() {
        AppLogger.folderAccess.info("Initializing folder access service")
        resolveBookmark()
    }

    func storeSelectedFolder(_ url: URL) {
        AppLogger.folderAccess.info("Picked folder: \(url.path(percentEncoded: false), privacy: .public)")
        stopAccessingSelectedFolder()

        let didStartAccessing = url.startAccessingSecurityScopedResource()
        AppLogger.folderAccess.info("Started security-scoped access: \(didStartAccessing, privacy: .public)")
        selectedFolderURL = url
        isAccessingSelectedFolder = didStartAccessing
        bookmarkInvalidated = false

        guard didStartAccessing else {
            lastErrorMessage = "The selected folder could not be opened with security-scoped access."
            AppLogger.folderAccess.error("Security-scoped access failed for picked folder")
            return
        }

        do {
            let bookmark = try url.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )

            UserDefaults.standard.set(bookmark, forKey: Keys.bookmark)
            lastErrorMessage = nil
            AppLogger.folderAccess.info("Saved folder bookmark successfully")
        } catch {
            // Keep the live URL for the current session even if bookmark persistence fails.
            lastErrorMessage = "Folder selected, but bookmark saving failed: \(error.localizedDescription)"
            AppLogger.folderAccess.error("Bookmark saving failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func clearSelectedFolder() {
        AppLogger.folderAccess.info("Clearing selected folder")
        stopAccessingSelectedFolder()
        UserDefaults.standard.removeObject(forKey: Keys.bookmark)
        selectedFolderURL = nil
    }

    private func resolveBookmark() {
        guard let bookmark = UserDefaults.standard.data(forKey: Keys.bookmark) else {
            AppLogger.folderAccess.info("No saved folder bookmark found")
            return
        }

        do {
            var isStale = false
            let url = try URL(
                resolvingBookmarkData: bookmark,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )

            if isStale {
                AppLogger.folderAccess.warning("Saved bookmark is stale")
                bookmarkInvalidated = true
                UserDefaults.standard.removeObject(forKey: Keys.bookmark)
                return
            }

            selectedFolderURL = url
            isAccessingSelectedFolder = url.startAccessingSecurityScopedResource()
            AppLogger.folderAccess.info("Resolved bookmark for folder: \(url.path(percentEncoded: false), privacy: .public)")
            AppLogger.folderAccess.info("Started security-scoped access from bookmark: \(self.isAccessingSelectedFolder, privacy: .public)")
            if !isAccessingSelectedFolder {
                lastErrorMessage = "Saved folder bookmark resolved, but security-scoped access could not be started."
                AppLogger.folderAccess.error("Security-scoped access failed for resolved bookmark")
            }
        } catch {
            bookmarkInvalidated = true
            lastErrorMessage = error.localizedDescription
            AppLogger.folderAccess.error("Bookmark resolution failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func stopAccessingSelectedFolder() {
        guard isAccessingSelectedFolder, let selectedFolderURL else {
            return
        }

        AppLogger.folderAccess.info("Stopping access to folder: \(selectedFolderURL.path(percentEncoded: false), privacy: .public)")
        selectedFolderURL.stopAccessingSecurityScopedResource()
        isAccessingSelectedFolder = false
    }
}

struct FolderPickerView: UIViewControllerRepresentable {
    let folderAccess: FolderAccess

    func makeCoordinator() -> Coordinator {
        Coordinator(folderAccess: folderAccess)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let controller = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        controller.delegate = context.coordinator
        controller.allowsMultipleSelection = false
        controller.shouldShowFileExtensions = true
        return controller
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let folderAccess: FolderAccess

        init(folderAccess: FolderAccess) {
            self.folderAccess = folderAccess
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else {
                AppLogger.folderAccess.warning("Document picker returned no URLs")
                return
            }

            folderAccess.storeSelectedFolder(url)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            AppLogger.folderAccess.info("Document picker was cancelled")
        }
    }
}
