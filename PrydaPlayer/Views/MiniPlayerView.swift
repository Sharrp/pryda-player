import SwiftUI

struct MiniPlayerView: View {
    let audioEngine: AudioEngine

    var body: some View {
        HStack(spacing: 12) {
            CoverArtworkView(artworkURL: audioEngine.artworkURL, dimension: 52)

            VStack(alignment: .leading, spacing: 3) {
                Text(audioEngine.currentFile?.titleName ?? "Nothing playing")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)

                Text(audioEngine.currentFile?.displayArtistName ?? "Eric Prydz")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                audioEngine.goToPrevious()
            } label: {
                Image(systemName: "backward.end.fill")
                    .font(.headline)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .disabled(!audioEngine.canGoPrevious)

            Button {
                audioEngine.togglePlayback()
            } label: {
                Image(systemName: audioEngine.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .frame(width: 42, height: 42)
            }
            .buttonStyle(.plain)

            Button {
                audioEngine.goToNext()
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.headline)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .disabled(!audioEngine.canGoNext)
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
