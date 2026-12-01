import SwiftUI

struct ContentView: View {
    @State private var folderAccess = FolderAccess()
    @State private var fileScanner = FileScanner()
    @State private var audioEngine = AudioEngine()
    @State private var histogramLibrary = HistogramLibrary()
    @State private var statsStore: StatsStore?
    @State private var isPresentingFolderPicker = false
    @State private var isPresentingSettings = false
    @State private var isPresentingNowPlaying = false
    @State private var nowPlayingDetent: PresentationDetent = .large
    @State private var didRestoreLaunchSession = false
    @State private var miniPlayerHeight: CGFloat = 0
    @AppStorage("library.filter.release") private var releaseFilter: LibraryFilter.Release = .all
    @AppStorage("library.grouping") private var grouping: LibraryGrouping = .alphabetical

    private let playbackSession = PlaybackSessionStore()

    private var listing: LibraryListing {
        LibraryListing.make(
            folder: fileScanner.rootFolder,
            filter: LibraryFilter(release: releaseFilter),
            grouping: grouping
        )
    }

    var body: some View {
        NavigationStack {
            Group {
                if folderAccess.selectedFolderURL == nil {
                    emptyState
                } else {
                    BrowseView(
                        folderAccess: folderAccess,
                        fileScanner: fileScanner,
                        audioEngine: audioEngine,
                        histogramLibrary: histogramLibrary,
                        listing: listing,
                        releaseFilter: $releaseFilter,
                        grouping: $grouping,
                        bottomInset: miniPlayerHeight,
                        onFirstPlaybackStarted: {
                            nowPlayingDetent = .large
                            isPresentingNowPlaying = true
                        }
                    )
                }
            }
            .navigationTitle("Player for Pryda lovers")
            .background(PrydaTheme.background)
            .foregroundStyle(PrydaTheme.ink)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if folderAccess.selectedFolderURL != nil {
                        Button {
                            isPresentingSettings = true
                        } label: {
                            Label("Settings", systemImage: "gearshape")
                        }
                    }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if audioEngine.currentFile != nil {
                MiniPlayerView(audioEngine: audioEngine)
                    .onTapGesture {
                        nowPlayingDetent = .large
                        isPresentingNowPlaying = true
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                    .background {
                        GeometryReader { proxy in
                            Color.clear
                                .preference(key: MiniPlayerHeightKey.self, value: proxy.size.height)
                        }
                    }
            }
        }
        .onPreferenceChange(MiniPlayerHeightKey.self) { newValue in
            miniPlayerHeight = newValue
        }
        .sheet(isPresented: $isPresentingFolderPicker) {
            FolderPickerView(folderAccess: folderAccess)
        }
        .sheet(isPresented: $isPresentingSettings) {
            SettingsView(
                folderAccess: folderAccess,
                statsStore: statsStore,
                statsNameResolver: statsNameResolver
            )
        }
        .sheet(isPresented: $isPresentingNowPlaying) {
            NowPlayingView(audioEngine: audioEngine, histogramLibrary: histogramLibrary)
                .presentationDetents([.large], selection: $nowPlayingDetent)
        }
        .tint(PrydaTheme.accent)
        .preferredColorScheme(.dark)
        .task {
            await scanLibraryAndRestoreSession()
        }
        .onChange(of: folderAccess.selectedFolderURL) { _, _ in
            Task {
                didRestoreLaunchSession = false
                await scanLibraryAndRestoreSession()
            }
        }
        .onChange(of: audioEngine.currentFile?.id) { _, newID in
            histogramLibrary.prepareCurrentTrack(audioEngine.currentFile)
            histogramLibrary.prepareUpcoming(audioEngine.upcomingFiles(limit: HistogramLibrary.lookahead))
            if newID == nil {
                miniPlayerHeight = 0
            }
        }
        .onChange(of: audioEngine.isPlaying) { _, isPlaying in
            histogramLibrary.setPlaybackActive(isPlaying)
        }
        .onChange(of: isPresentingNowPlaying) { _, isPresented in
            playbackSession.saveNowPlayingPresented(isPresented)
        }
        .alert("Folder access expired", isPresented: Binding(
            get: { folderAccess.bookmarkInvalidated },
            set: { folderAccess.bookmarkInvalidated = $0 }
        )) {
            Button("Media Location") {
                isPresentingFolderPicker = true
            }
            Button("Not Now", role: .cancel) {}
        } message: {
            Text("The saved bookmark is no longer valid. iOS, in its infinite whimsy, wants the folder selected again.")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "music.note.house")
                .font(.system(size: 54))
                .foregroundStyle(PrydaTheme.accent)

            Text("Choose your media location")
                .font(.title2.weight(.semibold))
                .foregroundStyle(PrydaTheme.ink)

            Text("The app reads nested folders, picks up `.m4a` and `.mp3`, and remembers the folder with a security-scoped bookmark.")
                .multilineTextAlignment(.center)
                .foregroundStyle(PrydaTheme.inkDim)
                .padding(.horizontal, 28)

            if let errorMessage = folderAccess.lastErrorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.red)
                    .padding(.horizontal, 20)
            }

            Button("Media Location") {
                isPresentingFolderPicker = true
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
        .background(PrydaTheme.background)
    }

    private func scanLibraryAndRestoreSession() async {
        await fileScanner.scanSelectedFolder(using: folderAccess)
        await histogramLibrary.setMediaRoot(folderAccess.selectedFolderURL)
        histogramLibrary.queueLibraryIndexing(fileScanner.rootFolder?.allFiles ?? [])
        await configureStatsStore()
        await restoreLaunchSessionIfNeeded()
        histogramLibrary.prepareCurrentTrack(audioEngine.currentFile)
        histogramLibrary.prepareUpcoming(audioEngine.upcomingFiles(limit: HistogramLibrary.lookahead))
    }

    private func configureStatsStore() async {
        guard let mediaRoot = folderAccess.selectedFolderURL else {
            audioEngine.statsTracker.setStore(nil)
            statsStore = nil
            return
        }

        do {
            let store = try StatsStore(mediaRootURL: mediaRoot)
            try await store.open()
            statsStore = store
            audioEngine.statsTracker.setStore(store)
        } catch {
            AppLogger.stats.error("Failed to open stats store: \(error.localizedDescription, privacy: .public)")
            statsStore = nil
            audioEngine.statsTracker.setStore(nil)
        }
    }

    private var statsNameResolver: (String) -> String {
        let lookup: [String: String] = (fileScanner.rootFolder?.allFiles ?? [])
            .reduce(into: [:]) { dict, file in
                dict[file.relativePath] = file.displayName
            }
        return { path in
            lookup[path] ?? URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        }
    }

    private func restoreLaunchSessionIfNeeded() async {
        guard !didRestoreLaunchSession, let rootFolder = fileScanner.rootFolder else {
            return
        }

        didRestoreLaunchSession = true

        let snapshot = playbackSession.snapshot
        audioEngine.setShuffleEnabled(snapshot.shuffleEnabled)

        guard
            let currentFileID = snapshot.currentFileID,
            let file = rootFolder.file(withID: currentFileID)
        else {
            return
        }

        // Restore against the same list Browse shows, so the filter and ordering survive a relaunch.
        var queueFiles = listing.orderedFiles
        if !queueFiles.contains(file) {
            queueFiles.insert(file, at: 0)
        }

        await audioEngine.restore(
            file: file,
            within: queueFiles,
            artworkURL: fileScanner.cachedCoverArtURL,
            position: snapshot.currentPlaybackPosition
        )

        if snapshot.isNowPlayingPresented {
            nowPlayingDetent = .large
            isPresentingNowPlaying = true
        }
    }
}

private struct MiniPlayerHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

#Preview {
    ContentView()
}
