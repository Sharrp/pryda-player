import SwiftUI

struct MiniPlayerView: View {
    let audioEngine: AudioEngine

    var body: some View {
        HStack(spacing: 12) {
            MiniSphereBadge(isPlaying: audioEngine.isPlaying)

            VStack(alignment: .leading, spacing: 3) {
                AutoScrollingText(
                    text: audioEngine.currentFile?.titleName ?? "Nothing playing",
                    font: .system(.subheadline, design: .rounded).weight(.semibold),
                    foregroundStyle: PrydaTheme.ink,
                    lineHeight: 20,
                    pointsPerSecond: 72
                )
                .frame(height: 20)

                Text(audioEngine.currentFile?.displayArtistEventName ?? "Eric Prydz")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .tracking(0.8)
                    .textCase(.uppercase)
                    .foregroundStyle(PrydaTheme.inkDim)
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
            .foregroundStyle(PrydaTheme.inkDim)
            .disabled(!audioEngine.canGoPrevious)

            Button {
                audioEngine.togglePlayback()
            } label: {
                Image(systemName: audioEngine.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .frame(width: 42, height: 42)
            }
            .buttonStyle(.plain)
            .foregroundStyle(PrydaTheme.ink)

            Button {
                audioEngine.goToNext()
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.headline)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .foregroundStyle(PrydaTheme.inkDim)
            .disabled(!audioEngine.canGoNext)
        }
        .padding(10)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(PrydaTheme.surface.opacity(0.92))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(PrydaTheme.inkFaint)
                }
                .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
        }
    }
}

private struct MiniSphereBadge: View {
    let isPlaying: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
            Canvas { canvasContext, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = min(size.width, size.height) * 0.36
                let pulse = isPlaying ? (sin(context.date.timeIntervalSinceReferenceDate * 2.6) + 1) * 0.5 : 0

                canvasContext.fill(
                    Path(ellipseIn: CGRect(x: 0, y: 0, width: size.width, height: size.height)),
                    with: .radialGradient(
                        Gradient(colors: [
                            PrydaTheme.accent.opacity(0.52 + pulse * 0.18),
                            PrydaTheme.halo.opacity(0.28),
                            PrydaTheme.background.opacity(0.2)
                        ]),
                        center: center,
                        startRadius: 1,
                        endRadius: size.width / 2
                    )
                )

                for index in 0..<34 {
                    let angle = Double(index) * 2.399 + context.date.timeIntervalSinceReferenceDate * (isPlaying ? 0.45 : 0.08)
                    let distance = radius * CGFloat(0.25 + Double(index % 11) / 12.0)
                    let point = CGPoint(
                        x: center.x + cos(angle) * distance,
                        y: center.y + sin(angle) * distance
                    )
                    canvasContext.fill(
                        Path(CGRect(x: point.x - 1, y: point.y - 1, width: 2, height: 2)),
                        with: .color(PrydaTheme.ink.opacity(0.45))
                    )
                }
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(Circle())
        .overlay {
            Circle()
                .strokeBorder(PrydaTheme.inkFaint)
        }
    }
}
