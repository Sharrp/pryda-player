import SwiftUI

struct BrowseView: View {
    let folderAccess: FolderAccess
    let fileScanner: FileScanner
    let audioEngine: AudioEngine
    let histogramLibrary: HistogramLibrary
    @Binding var releaseFilter: LibraryFilter.Release
    var bottomInset: CGFloat = 0
    var onFirstPlaybackStarted: () -> Void = {}

    var body: some View {
        Group {
            if let rootFolder = fileScanner.rootFolder {
                LibraryListView(
                    folder: rootFolder,
                    artworkURL: fileScanner.cachedCoverArtURL,
                    audioEngine: audioEngine,
                    histogramLibrary: histogramLibrary,
                    releaseFilter: $releaseFilter,
                    bottomInset: bottomInset,
                    onFirstPlaybackStarted: onFirstPlaybackStarted
                )
                .refreshable {
                    await fileScanner.scanSelectedFolder(using: folderAccess)
                    await histogramLibrary.setMediaRoot(folderAccess.selectedFolderURL)
                    histogramLibrary.queueLibraryIndexing(fileScanner.rootFolder?.allFiles ?? [])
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

private struct LibraryListView: View {
    let folder: Folder
    let artworkURL: URL?
    let audioEngine: AudioEngine
    let histogramLibrary: HistogramLibrary
    @Binding var releaseFilter: LibraryFilter.Release
    let bottomInset: CGFloat
    let onFirstPlaybackStarted: () -> Void

    private var filter: LibraryFilter {
        LibraryFilter(release: releaseFilter)
    }

    private var visibleFiles: [AudioFile] {
        filter.apply(to: folder.allSortedFiles)
    }

    private var trackSections: [TrackSection] {
        TrackSection.group(files: visibleFiles)
    }

    var body: some View {
        List {
            Section {
                if trackSections.isEmpty {
                    ContentUnavailableView(
                        "No tracks here",
                        systemImage: "music.note.list",
                        description: Text(filter.isActive
                                          ? "No tracks match the current filter. Try widening it."
                                          : "This library is empty. A bold artistic choice, but not very playable.")
                    )
                    .foregroundStyle(PrydaTheme.inkDim)
                }
            } header: {
                tracksHeader
            }
            .sectionIndexLabel(nil)

            ForEach(trackSections) { trackSection in
                Section {
                    ForEach(trackSection.files) { file in
                        Button {
                            Task {
                                let shouldPresentNowPlaying = !audioEngine.isPlaying
                                await audioEngine.play(file: file, within: visibleFiles, artworkURL: artworkURL)
                                if shouldPresentNowPlaying {
                                    onFirstPlaybackStarted()
                                }
                            }
                        } label: {
                            AudioFileRow(file: file)
                        }
                        .buttonStyle(.plain)
                        .onAppear {
                            histogramLibrary.preheatVisibleTrack(file)
                        }
                    }
                } header: {
                    Text(trackSection.title)
                }
                .sectionIndexLabel(trackSection.title)
            }
        }
        .listSectionIndexVisibility(.visible)
        .navigationTitle("Library")
        .scrollContentBackground(.hidden)
        .background(PrydaTheme.background)
        .foregroundStyle(PrydaTheme.ink)
        .contentMargins(.bottom, bottomInset + 12, for: .scrollContent)
        .contentMargins(.bottom, bottomInset + 12, for: .scrollIndicators)
    }

    private var tracksHeader: some View {
        HStack {
            Text("Tracks")

            Spacer()

            Menu {
                Picker("Release", selection: $releaseFilter) {
                    ForEach(LibraryFilter.Release.allCases) { option in
                        Text(option.label).tag(option)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                HStack(spacing: 6) {
                    Text(releaseFilter.label)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textCase(nil)
                        .foregroundStyle(PrydaTheme.accent)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(PrydaTheme.accent)
                }
            }
            .buttonStyle(.plain)
        }
    }
}

private struct TrackSection: Identifiable {
    let title: String
    let files: [AudioFile]

    var id: String { title }

    static func group(files: [AudioFile]) -> [TrackSection] {
        Dictionary(grouping: files, by: sectionTitle)
            .map { title, files in
                TrackSection(title: title, files: files)
            }
            .sorted { lhs, rhs in
                if lhs.title == "#" {
                    return false
                }
                if rhs.title == "#" {
                    return true
                }

                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
    }

    private static func sectionTitle(for file: AudioFile) -> String {
        guard let firstScalar = file.titleName.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.first else {
            return "#"
        }

        let firstCharacter = String(firstScalar).uppercased()
        guard firstCharacter.range(of: #"^[A-Z]$"#, options: .regularExpression) != nil else {
            return "#"
        }

        return firstCharacter
    }
}

private struct AudioFileRow: View {
    let file: AudioFile

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(file.titleName)
                .font(.body)
                .foregroundStyle(PrydaTheme.ink)
                .lineLimit(1)
                .truncationMode(.tail)

            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(file.displayArtistEventName)
                    .font(.subheadline)
                    .foregroundStyle(PrydaTheme.inkDim)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 12)

                Text(durationLabel)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(PrydaTheme.inkDim)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .listRowBackground(PrydaTheme.surface.opacity(0.55))
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 30))
    }

    private var durationLabel: String {
        guard let duration = file.duration else {
            return file.isMix ? "Mix" : ""
        }

        return file.isMix ? "Mix • \(duration.formattedClock)" : duration.formattedClock
    }
}
