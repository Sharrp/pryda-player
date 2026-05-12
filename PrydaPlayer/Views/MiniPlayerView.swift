import SwiftUI

struct MiniPlayerView: View {
    let audioEngine: AudioEngine

    private var playerPalette: PrydaPalette {
        audioEngine.isPlaying ? PrydaTheme.palette(for: histogramSeed) : PrydaTheme.pausedPalette
    }

    private var titleColor: Color {
        audioEngine.isPlaying ? PrydaTheme.ink : PrydaTheme.pausedInk
    }

    private var secondaryColor: Color {
        audioEngine.isPlaying ? PrydaTheme.inkDim : PrydaTheme.pausedInkDim
    }

    private var primaryControlColor: Color {
        playerPalette.accent.opacity(0.95)
    }

    private var secondaryControlColor: Color {
        playerPalette.accent.opacity(0.58)
    }

    private var histogramSeed: Int {
        audioEngine.currentFile?.filename.unicodeScalars.reduce(17) { partial, scalar in
            partial &+ Int(scalar.value)
        } ?? 17
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                AutoScrollingText(
                    text: audioEngine.currentFile?.titleName ?? "Nothing playing",
                    font: .system(.subheadline, design: .rounded).weight(.semibold),
                    foregroundStyle: titleColor,
                    lineHeight: 20,
                    pointsPerSecond: 72
                )
                .frame(height: 20)

                Text(audioEngine.currentFile?.displayArtistEventName ?? "Eric Prydz")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .tracking(0.8)
                    .textCase(.uppercase)
                    .foregroundStyle(secondaryColor)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

            Spacer()

            Button {
                audioEngine.goToPrevious()
            } label: {
                Image(systemName: "backward.end.fill")
                    .font(.headline)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .foregroundStyle(secondaryControlColor)
            .disabled(!audioEngine.canGoPrevious)

            Button {
                audioEngine.togglePlayback()
            } label: {
                Image(systemName: audioEngine.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .frame(width: 42, height: 42)
            }
            .buttonStyle(.plain)
            .foregroundStyle(primaryControlColor)

            Button {
                audioEngine.goToNext()
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.headline)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .foregroundStyle(secondaryControlColor)
            .disabled(!audioEngine.canGoNext)
        }
        .padding(10)
        .animation(PrydaMotion.playerState, value: audioEngine.isPlaying)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(PrydaTheme.surface.opacity(0.92))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(playerPalette.accent.opacity(audioEngine.isPlaying ? 0.28 : 0.18))
                }
                .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
        }
    }
}
