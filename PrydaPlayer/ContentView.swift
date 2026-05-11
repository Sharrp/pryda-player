import SwiftUI

struct ContentView: View {
    @State private var folderAccess = FolderAccess()
    @State private var fileScanner = FileScanner()
    @State private var audioEngine = AudioEngine()
    @State private var isPresentingFolderPicker = false
    @State private var isPresentingNowPlaying = false
    @State private var nowPlayingDetent: PresentationDetent = .large

    var body: some View {
        NavigationStack {
            Group {
                if folderAccess.selectedFolderURL == nil {
                    emptyState
                } else {
                    BrowseView(
                        folderAccess: folderAccess,
                        fileScanner: fileScanner,
                        audioEngine: audioEngine
                    )
                }
            }
            .navigationTitle("Pryda Player")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if folderAccess.selectedFolderURL != nil {
                        Button("Choose Folder") {
                            isPresentingFolderPicker = true
                        }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if audioEngine.currentFile != nil {
                MiniPlayerView(audioEngine: audioEngine)
                    .onTapGesture {
                        nowPlayingDetent = .large
                        isPresentingNowPlaying = true
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }
        }
        .sheet(isPresented: $isPresentingFolderPicker) {
            FolderPickerView(folderAccess: folderAccess)
        }
        .sheet(isPresented: $isPresentingNowPlaying) {
            NowPlayingView(audioEngine: audioEngine)
                .presentationDetents([.large], selection: $nowPlayingDetent)
        }
        .task {
            await fileScanner.scanSelectedFolder(using: folderAccess)
        }
        .onChange(of: folderAccess.selectedFolderURL) { _, _ in
            Task {
                await fileScanner.scanSelectedFolder(using: folderAccess)
            }
        }
        .alert("Folder access expired", isPresented: Binding(
            get: { folderAccess.bookmarkInvalidated },
            set: { folderAccess.bookmarkInvalidated = $0 }
        )) {
            Button("Choose Folder") {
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
                .foregroundStyle(.tint)

            Text("Choose your iCloud music folder")
                .font(.title2.weight(.semibold))

            Text("The app reads nested folders, picks up `.m4a` and `.mp3`, and remembers the folder with a security-scoped bookmark.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 28)

            if let errorMessage = folderAccess.lastErrorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.red)
                    .padding(.horizontal, 20)
            }

            Button("Choose Folder") {
                isPresentingFolderPicker = true
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

#Preview {
    ContentView()
}
