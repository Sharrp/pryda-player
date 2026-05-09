import SwiftUI

struct MiniPlayerView: View {
    let audioEngine: AudioEngine

    var body: some View {
        HStack(spacing: 12) {
            CoverArtworkView(artworkURL: audioEngine.artworkURL, dimension: 52)

            VStack(alignment: .leading, spacing: 3) {
                Text(audioEngine.currentFile?.displayName ?? "Nothing playing")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)

                Text(audioEngine.currentFile?.isMix == true ? "Mix in progress" : "Track")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                audioEngine.togglePlayback()
            } label: {
                Image(systemName: audioEngine.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .frame(width: 42, height: 42)
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
