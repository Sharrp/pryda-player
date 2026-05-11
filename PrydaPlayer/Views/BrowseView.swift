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
    let onFirstPlaybackStarted: () -> Void
    @State private var selectedSubfolder: Folder?

    var body: some View {
        List {
            Section {
                if !folder.sortedFiles.isEmpty {
                    ForEach(folder.sortedFiles) { file in
                        Button {
                            Task {
                                let shouldPresentNowPlaying = !audioEngine.isPlaying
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
                } else {
                    ContentUnavailableView(
                        "No tracks here",
                        systemImage: "music.note.list",
                        description: Text(folder.sortedSubfolders.isEmpty
                                          ? "This folder is empty. A bold artistic choice, but not very playable."
                                          : "Open the folder menu to jump into a child folder with tracks.")
                    )
                    .foregroundStyle(PrydaTheme.inkDim)
                }
            } header: {
                tracksHeader
            }
        }
        .navigationTitle(isRoot ? "Library" : folder.name)
        .navigationDestination(item: $selectedSubfolder) { subfolder in
            FolderDetailView(
                folder: subfolder,
                artworkURL: artworkURL,
                audioEngine: audioEngine,
                isRoot: false,
                onFirstPlaybackStarted: onFirstPlaybackStarted
            )
            .navigationTitle(subfolder.name)
        }
        .scrollContentBackground(.hidden)
        .background(PrydaTheme.background)
        .foregroundStyle(PrydaTheme.ink)
    }

    private var tracksHeader: some View {
        HStack {
            Text("Tracks")

            Spacer()

            if folder.sortedSubfolders.isEmpty {
                folderHeaderLabel
            } else {
                Menu {
                    ForEach(folder.sortedSubfolders) { subfolder in
                        Button {
                            selectedSubfolder = subfolder
                        } label: {
                            Text(subfolder.name)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        folderHeaderLabel
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.semibold))
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var folderHeaderLabel: some View {
        Text(folder.name)
            .lineLimit(1)
            .truncationMode(.middle)
            .textCase(nil)
            .foregroundStyle(PrydaTheme.accent)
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
