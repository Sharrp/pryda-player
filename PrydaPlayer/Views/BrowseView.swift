import SwiftUI

struct BrowseView: View {
    let folderAccess: FolderAccess
    let fileScanner: FileScanner
    let audioEngine: AudioEngine
    let histogramLibrary: HistogramLibrary
    let listing: LibraryListing
    @Binding var releaseFilter: LibraryFilter.Release
    @Binding var grouping: LibraryGrouping
    var bottomInset: CGFloat = 0
    var onFirstPlaybackStarted: () -> Void = {}

    var body: some View {
        Group {
            if fileScanner.rootFolder != nil {
                LibraryListView(
                    listing: listing,
                    artworkURL: fileScanner.cachedCoverArtURL,
                    audioEngine: audioEngine,
                    histogramLibrary: histogramLibrary,
                    releaseFilter: $releaseFilter,
                    grouping: $grouping,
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
    let listing: LibraryListing
    let artworkURL: URL?
    let audioEngine: AudioEngine
    let histogramLibrary: HistogramLibrary
    @Binding var releaseFilter: LibraryFilter.Release
    @Binding var grouping: LibraryGrouping
    let bottomInset: CGFloat
    let onFirstPlaybackStarted: () -> Void

    private var isFilterActive: Bool {
        releaseFilter != .all
    }

    var body: some View {
        List {
            Section {
                if listing.isEmpty {
                    ContentUnavailableView(
                        "No tracks here",
                        systemImage: "music.note.list",
                        description: Text(isFilterActive
                                          ? "No tracks match the current filter. Try widening it."
                                          : "This library is empty. A bold artistic choice, but not very playable.")
                    )
                    .foregroundStyle(PrydaTheme.inkDim)
                }
            } header: {
                tracksHeader
            }
            .sectionIndexLabel(nil)

            ForEach(listing.sections) { section in
                Section {
                    ForEach(section.files) { file in
                        Button {
                            start {
                                // Episodes are numbered in a deliberate order, so playing one drops out of shuffle.
                                if grouping == .bySource {
                                    audioEngine.setShuffleEnabled(false)
                                }
                                await audioEngine.play(file: file, within: listing.orderedFiles, artworkURL: artworkURL)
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
                    Text(section.title)
                }
                .sectionIndexLabel(section.indexLabel)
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
        HStack(spacing: 14) {
            Button {
                start { await audioEngine.playShuffled(from: listing.orderedFiles, artworkURL: artworkURL) }
            } label: {
                HStack(spacing: 7) {
                    Text("Shuffle")
                        .textCase(nil)
                    Image(systemName: "shuffle")
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(PrydaTheme.accent)
                .frame(height: 34)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(listing.isEmpty)
            .accessibilityLabel("Shuffle all")

            Spacer(minLength: 8)

            Menu {
                Picker("Group", selection: $grouping) {
                    ForEach(LibraryGrouping.allCases) { option in
                        Text(option.label).tag(option)
                    }
                }
                .pickerStyle(.inline)

                Picker("Release", selection: $releaseFilter) {
                    ForEach(LibraryFilter.Release.allCases) { option in
                        Text(option.label).tag(option)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                HStack(spacing: 6) {
                    Text(menuSummary)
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

    private var menuSummary: String {
        isFilterActive ? "\(grouping.label) · \(releaseFilter.label)" : grouping.label
    }

    private func start(_ operation: @escaping () async -> Void) {
        Task {
            let shouldPresentNowPlaying = !audioEngine.isPlaying
            await operation()
            if shouldPresentNowPlaying {
                onFirstPlaybackStarted()
            }
        }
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

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(file.displayArtistEventName)
                    .font(.subheadline)
                    .foregroundStyle(PrydaTheme.inkDim)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 10)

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
