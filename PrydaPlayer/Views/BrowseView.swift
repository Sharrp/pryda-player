import SwiftUI

struct BrowseView: View {
    let folderAccess: FolderAccess
    let fileScanner: FileScanner
    let audioEngine: AudioEngine
    let presentNowPlaying: () -> Void

    var body: some View {
        Group {
            if let rootFolder = fileScanner.rootFolder {
                FolderDetailView(
                    folder: rootFolder,
                    artworkURL: fileScanner.cachedCoverArtURL,
                    audioEngine: audioEngine,
                    presentNowPlaying: presentNowPlaying,
                    isRoot: true,
                    folderPath: fileScanner.libraryPathDescription ?? rootFolder.url.path(percentEncoded: false)
                )
                .refreshable {
                    await fileScanner.scanSelectedFolder(using: folderAccess)
                }
            } else if fileScanner.isScanning {
                ProgressView("Scanning library…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView(
                    "Nothing found yet",
                    systemImage: "opticaldiscdrive",
                    description: Text(fileScanner.lastErrorMessage ?? "Pick a folder or pull to refresh after the files finish syncing from iCloud.")
                )
            }
        }
    }
}

private struct FolderDetailView: View {
    let folder: Folder
    let artworkURL: URL?
    let audioEngine: AudioEngine
    let presentNowPlaying: () -> Void
    let isRoot: Bool
    let folderPath: String

    var body: some View {
        List {
            if isRoot {
                Section("Library") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(folderPath)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)

                        Text("\(folder.fileCount) audio files")
                            .font(.subheadline.weight(.medium))
                    }
                    .padding(.vertical, 4)
                }
            }

            if !folder.sortedSubfolders.isEmpty {
                Section("Folders") {
                    ForEach(folder.sortedSubfolders) { subfolder in
                        NavigationLink(subfolder.name) {
                            FolderDetailView(
                                folder: subfolder,
                                artworkURL: artworkURL,
                                audioEngine: audioEngine,
                                presentNowPlaying: presentNowPlaying,
                                isRoot: false,
                                folderPath: folderPath
                            )
                            .navigationTitle(subfolder.name)
                        }
                        .badge(subfolder.fileCount)
                    }
                }
            }

            if !folder.sortedFiles.isEmpty {
                Section("Tracks") {
                    ForEach(folder.sortedFiles) { file in
                        Button {
                            Task {
                                await audioEngine.play(file: file, within: folder.sortedFiles, artworkURL: artworkURL)
                                presentNowPlaying()
                            }
                        } label: {
                            AudioFileRow(file: file)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .navigationTitle(isRoot ? "Library" : folder.name)
    }
}

private struct AudioFileRow: View {
    let file: AudioFile

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: file.isMix ? "waveform.circle.fill" : "music.note")
                .font(.title3)
                .foregroundStyle(file.isMix ? .orange : Color.accentColor)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 4) {
                Text(file.displayName)
                    .foregroundStyle(.primary)
                HStack(spacing: 8) {
                    Text(file.isMix ? "Mix" : "Track")
                    if let duration = file.duration {
                        Text(duration.formattedClock)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
