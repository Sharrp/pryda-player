import SwiftUI

struct ContentView: View {
    @State private var folderAccess = FolderAccess()
    @State private var fileScanner = FileScanner()
    @State private var audioEngine = AudioEngine()
    @State private var histogramLibrary = HistogramLibrary()
    @State private var isPresentingFolderPicker = false
    @State private var isPresentingSettings = false
    @State private var isPresentingNowPlaying = false
    @State private var nowPlayingDetent: PresentationDetent = .large
    @State private var didRestoreLaunchSession = false
    @State private var miniPlayerHeight: CGFloat = 0
    @AppStorage("library.filter.release") private var releaseFilter: LibraryFilter.Release = .all

    private let playbackSession = PlaybackSessionStore()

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
                        releaseFilter: $releaseFilter,
                        bottomInset: miniPlayerHeight,
                        onFirstPlaybackStarted: {
                            nowPlayingDetent = .large
                            isPresentingNowPlaying = true
                        }
                    )
                }
            }
            .navigationTitle("Pryda Player")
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
            SettingsView(folderAccess: folderAccess)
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
        await restoreLaunchSessionIfNeeded()
        histogramLibrary.prepareCurrentTrack(audioEngine.currentFile)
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
            let context = rootFolder.playbackContext(forFileID: currentFileID)
        else {
            return
        }

        await audioEngine.restore(
            file: context.file,
            within: context.folderFiles,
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
