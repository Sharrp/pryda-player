import SwiftUI

struct MiniPlayerView: View {
    let audioEngine: AudioEngine

    private var titleColor: Color {
        audioEngine.isPlaying ? PrydaTheme.ink : PrydaTheme.pausedInk
    }

    private var secondaryColor: Color {
        audioEngine.isPlaying ? PrydaTheme.inkDim : PrydaTheme.pausedInkDim
    }

    var body: some View {
        HStack(spacing: 12) {
            MiniSphereBadge(isPlaying: audioEngine.isPlaying)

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
            .foregroundStyle(secondaryColor)
            .disabled(!audioEngine.canGoPrevious)

            Button {
                audioEngine.togglePlayback()
            } label: {
                Image(systemName: audioEngine.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .frame(width: 42, height: 42)
            }
            .buttonStyle(.plain)
            .foregroundStyle(titleColor)

            Button {
                audioEngine.goToNext()
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.headline)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .foregroundStyle(secondaryColor)
            .disabled(!audioEngine.canGoNext)
        }
        .padding(10)
        .animation(PrydaMotion.smooth(duration: 0.23), value: audioEngine.isPlaying)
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
    @State private var accumulatedMotionTime: TimeInterval = 0
    @State private var motionStartReferenceTime: TimeInterval?

    private var badgeScale: CGFloat {
        isPlaying ? 1 : 0.8
    }

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
                Canvas { canvasContext, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let time = animationTime(for: context.date.timeIntervalSinceReferenceDate)
                    let pulse = isPlaying ? (sin(time * 2.6) + 1) * 0.5 : 0

                    canvasContext.fill(
                        Path(ellipseIn: CGRect(x: 0, y: 0, width: size.width, height: size.height)),
                        with: .radialGradient(
                            Gradient(colors: [
                                (isPlaying ? PrydaTheme.accent : PrydaTheme.pausedInk).opacity(0.52 + pulse * 0.18),
                                (isPlaying ? PrydaTheme.halo : PrydaTheme.pausedInkDim).opacity(0.28),
                                PrydaTheme.background.opacity(0.2)
                            ]),
                            center: center,
                            startRadius: 1,
                            endRadius: size.width / 2
                        )
                    )
                }
            }
            TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
                Canvas { canvasContext, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let radius = min(size.width, size.height) * 0.36
                    let time = animationTime(for: context.date.timeIntervalSinceReferenceDate)

                    for index in 0..<34 {
                        let angle = Double(index) * 2.399 + time * 0.45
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
            .scaleEffect(badgeScale)
            .animation(PrydaMotion.smooth(duration: 0.23), value: badgeScale)
        }
        .frame(width: 52, height: 52)
        .clipShape(Circle())
        .overlay {
            Circle()
                .strokeBorder(PrydaTheme.inkFaint)
        }
        .onAppear {
            if isPlaying {
                motionStartReferenceTime = Date.timeIntervalSinceReferenceDate
            }
        }
        .onChange(of: isPlaying) { _, playing in
            let now = Date.timeIntervalSinceReferenceDate
            if playing {
                motionStartReferenceTime = now
            } else if let motionStartReferenceTime {
                accumulatedMotionTime += now - motionStartReferenceTime
                self.motionStartReferenceTime = nil
            }
        }
    }

    private func animationTime(for currentReferenceTime: TimeInterval) -> TimeInterval {
        guard let motionStartReferenceTime else {
            return accumulatedMotionTime
        }

        return accumulatedMotionTime + (currentReferenceTime - motionStartReferenceTime)
    }
}
