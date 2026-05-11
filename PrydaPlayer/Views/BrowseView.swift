import SwiftUI

struct BrowseView: View {
    let folderAccess: FolderAccess
    let fileScanner: FileScanner
    let audioEngine: AudioEngine
    var onFirstPlaybackStarted: () -> Void = {}

    var body: some View {
        Group {
            if let rootFolder = fileScanner.rootFolder {
                FolderDetailView(
                    folder: rootFolder,
                    artworkURL: fileScanner.cachedCoverArtURL,
                    audioEngine: audioEngine,
                    isRoot: true,
                    folderPath: fileScanner.libraryPathDescription ?? rootFolder.url.path(percentEncoded: false),
                    onFirstPlaybackStarted: onFirstPlaybackStarted
                )
                .refreshable {
                    await fileScanner.scanSelectedFolder(using: folderAccess)
                }
            } else if fileScanner.isScanning {
                ProgressView("Scanning library…")
                    .tint(PrydaTheme.accent)
                    .foregroundStyle(PrydaTheme.inkDim)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(PrydaTheme.background)
            } else {
                ContentUnavailableView(
                    "Nothing found yet",
                    systemImage: "opticaldiscdrive",
                    description: Text(fileScanner.lastErrorMessage ?? "Pick a folder or pull to refresh after the files finish syncing from iCloud.")
                )
                .foregroundStyle(PrydaTheme.ink)
                .background(PrydaTheme.background)
            }
        }
    }
}

private struct FolderDetailView: View {
    let folder: Folder
    let artworkURL: URL?
    let audioEngine: AudioEngine
    let isRoot: Bool
    let folderPath: String
    let onFirstPlaybackStarted: () -> Void

    var body: some View {
        List {
            if isRoot {
                Section("Library") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(folderPath)
                            .font(.footnote)
                            .foregroundStyle(PrydaTheme.inkDim)
                            .textSelection(.enabled)

                        Text("\(folder.fileCount) audio files")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(PrydaTheme.ink)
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
                                isRoot: false,
                                folderPath: folderPath,
                                onFirstPlaybackStarted: onFirstPlaybackStarted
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
                                let shouldPresentNowPlaying = audioEngine.currentFile == nil
                                await audioEngine.play(file: file, within: folder.sortedFiles, artworkURL: artworkURL)
                                if shouldPresentNowPlaying {
                                    onFirstPlaybackStarted()
                                }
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
        .scrollContentBackground(.hidden)
        .background(PrydaTheme.background)
        .foregroundStyle(PrydaTheme.ink)
    }
}

private struct AudioFileRow: View {
    let file: AudioFile

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: file.isMix ? "waveform.circle.fill" : "music.note")
                .font(.title3)
                .foregroundStyle(file.isMix ? PrydaTheme.accentSecondary : PrydaTheme.accent)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 4) {
                Text(file.titleName)
                    .foregroundStyle(PrydaTheme.ink)
                Text(file.displayArtistEventName)
                    .font(.subheadline)
                    .foregroundStyle(PrydaTheme.inkDim)
                    .lineLimit(1)
                    .truncationMode(.tail)
                HStack(spacing: 8) {
                    if file.isMix {
                        Text("Mix")
                    }
                    if let duration = file.duration {
                        Text(duration.formattedClock)
                    }
                }
                .font(.caption)
                .foregroundStyle(PrydaTheme.inkDim)
            }

            Spacer()
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .listRowBackground(PrydaTheme.surface.opacity(0.55))
    }
}
