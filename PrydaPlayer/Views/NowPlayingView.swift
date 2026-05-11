import SwiftUI

struct NowPlayingView: View {
    let audioEngine: AudioEngine
    @State private var scrubPosition: Double = 0
    @State private var isScrubbing = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                CoverArtworkView(artworkURL: audioEngine.artworkURL, dimension: 280)
                    .padding(.top, 12)

                VStack(spacing: 10) {
                    Text(audioEngine.currentFile?.titleName ?? "Nothing playing")
                        .font(.title2.weight(.bold))
                        .multilineTextAlignment(.center)

                    Text(audioEngine.currentFile?.displayArtistName ?? "Choose a folder to start.")
                        .font(.headline)
                        .foregroundStyle(.secondary)

                    Text(audioEngine.currentFile?.parentFolder ?? "Choose a folder to start.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                VStack(spacing: 8) {
                    Slider(
                        value: Binding(
                            get: { isScrubbing ? scrubPosition : audioEngine.currentTime },
                            set: { scrubPosition = $0 }
                        ),
                        in: 0...max(audioEngine.duration, 1),
                        onEditingChanged: handleScrubChange(_:)
                    )

                    HStack {
                        Text((isScrubbing ? scrubPosition : audioEngine.currentTime).formattedClock)
                        Spacer()
                        Text(audioEngine.duration.formattedClock)
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                }

                HStack(spacing: 28) {
                    Button {
                        audioEngine.goToPrevious()
                    } label: {
                        PlayerControlLabel(symbolName: "backward.end.fill", title: "Prev")
                    }
                    .disabled(!audioEngine.canGoPrevious)

                    if audioEngine.currentFile?.isMix == true {
                        Button {
                            audioEngine.skip(seconds: -15)
                        } label: {
                            PlayerControlLabel(symbolName: "gobackward.15", title: "-15")
                        }
                    }

                    Button {
                        audioEngine.togglePlayback()
                    } label: {
                        Image(systemName: audioEngine.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 72))
                    }
                    .buttonStyle(.plain)

                    if audioEngine.currentFile?.isMix == true {
                        Button {
                            audioEngine.skip(seconds: 15)
                        } label: {
                            PlayerControlLabel(symbolName: "goforward.15", title: "+15")
                        }
                    }

                    Button {
                        audioEngine.goToNext()
                    } label: {
                        PlayerControlLabel(symbolName: "forward.end.fill", title: "Next")
                    }
                    .disabled(!audioEngine.canGoNext)
                }
                .padding(.top, 6)

                Toggle(isOn: Binding(
                    get: { audioEngine.shuffleEnabled },
                    set: { audioEngine.setShuffleEnabled($0) }
                )) {
                    Label("Shuffle", systemImage: "shuffle")
                        .font(.headline)
                }
                .toggleStyle(.switch)
            }
            .padding(24)
        }
        .onAppear {
            scrubPosition = audioEngine.currentTime
        }
        .onChange(of: audioEngine.currentTime) { _, newValue in
            if !isScrubbing {
                scrubPosition = newValue
            }
        }
    }

    private func handleScrubChange(_ editing: Bool) {
        isScrubbing = editing
        if !editing {
            audioEngine.seek(to: scrubPosition)
        }
    }
}

private struct PlayerControlLabel: View {
    let symbolName: String
    let title: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbolName)
                .font(.title)
            Text(title)
                .font(.caption2.weight(.semibold))
        }
        .frame(width: 56)
        .foregroundStyle(.primary)
    }
}

struct CoverArtworkView: View {
    let artworkURL: URL?
    let dimension: CGFloat

    var body: some View {
        Group {
            if let artworkURL,
               let image = UIImage(contentsOfFile: artworkURL.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    LinearGradient(
                        colors: [.orange, .pink, .blue],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "music.note.list")
                        .font(.system(size: dimension * 0.28, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
        }
        .frame(width: dimension, height: dimension)
        .clipShape(RoundedRectangle(cornerRadius: dimension * 0.1, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: dimension * 0.1, style: .continuous)
                .strokeBorder(.white.opacity(0.18))
        }
        .shadow(color: .black.opacity(0.16), radius: 18, y: 10)
    }
}
