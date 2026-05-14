import SwiftUI

struct NowPlayingView: View {
    @Environment(\.dismiss) private var dismiss

    @Bindable var audioEngine: AudioEngine
    @Bindable var histogramLibrary: HistogramLibrary
    @State private var scrubPosition: Double = 0
    @State private var isScrubbing = false

    private var currentPosition: Double {
        isScrubbing ? scrubPosition : audioEngine.currentTime
    }

    private var currentPalette: PrydaPalette {
        PrydaTheme.palette(for: histogramSeed)
    }

    private var playerPalette: PrydaPalette {
        audioEngine.isPlaying ? currentPalette : PrydaTheme.pausedPalette
    }

    private var titleColor: Color {
        audioEngine.isPlaying ? PrydaTheme.ink : PrydaTheme.pausedInk
    }

    private var secondaryTextColor: Color {
        audioEngine.isPlaying ? PrydaTheme.inkDim : PrydaTheme.pausedInkDim
    }

    private let horizontalPadding: CGFloat = 22

    var body: some View {
        ZStack {
            PrydaTheme.background
                .ignoresSafeArea()

            AnimatedSphereView(palette: playerPalette, isPlaying: audioEngine.isPlaying, isDimmed: isScrubbing)
                .opacity(isScrubbing ? 0.4 : 1)
                .ignoresSafeArea()

            PlayerVignette()
                .opacity(isScrubbing ? 0.7 : 1)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                    .opacity(isScrubbing ? 0.32 : 1)
                    .padding(.top, 8)

                titleBlock
                    .opacity(isScrubbing ? 0.32 : 1)
                    .padding(.top, 36)

                Spacer(minLength: 220)

                VStack(spacing: 8) {
                    HistogramSeekBand(
                        currentTime: currentPosition,
                        duration: max(audioEngine.duration, 1),
                        isScrubbing: isScrubbing,
                        histogramState: histogramLibrary.currentTrackState,
                        palette: playerPalette,
                        timeColor: secondaryTextColor,
                        onScrubChanged: { value in
                            scrubPosition = value
                            isScrubbing = true
                        },
                        onScrubEnded: { value in
                            scrubPosition = value
                            audioEngine.seek(to: value)
                            withAnimation(PrydaMotion.smooth(duration: 0.32)) {
                                isScrubbing = false
                            }
                        }
                    )

                    controlRow
                        .opacity(isScrubbing ? 0.42 : 1)
                }
                .padding(.bottom, 18)
            }
            .padding(.horizontal, horizontalPadding)
            .foregroundStyle(PrydaTheme.ink)
        }
        .preferredColorScheme(.dark)
        .animation(PrydaMotion.playerState, value: audioEngine.isPlaying)
        .onAppear {
            scrubPosition = audioEngine.currentTime
            histogramLibrary.prepareCurrentTrack(audioEngine.currentFile)
        }
        .onChange(of: audioEngine.currentTime) { _, newValue in
            if !isScrubbing {
                scrubPosition = newValue
            }
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 19, weight: .light))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .foregroundStyle(secondaryTextColor)

            Spacer()

            Text(breadcrumb)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .tracking(2.2)
                .foregroundStyle(secondaryTextColor)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Spacer()

            Color.clear
                .frame(width: 36, height: 36)
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(metaLine)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .tracking(1.8)
                .textCase(.uppercase)
                .foregroundStyle(secondaryTextColor)
                .lineLimit(1)
                .truncationMode(.tail)

            AutoScrollingText(
                text: audioEngine.currentFile?.titleName ?? "Nothing playing",
                font: .custom("Avenir Next", size: 30).weight(.medium),
                foregroundStyle: titleColor,
                lineHeight: 38,
                pointsPerSecond: 70,
                leadingInset: horizontalPadding
            )
            .frame(maxWidth: .infinity, minHeight: 38, maxHeight: 38, alignment: .leading)
            .padding(.horizontal, -horizontalPadding)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var controlRow: some View {
        HStack {
            PlayerIconButton(
                systemName: "shuffle",
                size: 24,
                palette: playerPalette,
                isActive: audioEngine.shuffleEnabled,
                accessibilityLabel: "Shuffle",
                accessibilityValue: audioEngine.shuffleEnabled ? "On" : "Off"
            ) {
                audioEngine.setShuffleEnabled(!audioEngine.shuffleEnabled)
            }

            PlayerIconButton(systemName: "backward.end", size: 26, isEnabled: audioEngine.canGoPrevious, palette: playerPalette) {
                audioEngine.goToPrevious()
            }

            PlayerIconButton(systemName: audioEngine.isPlaying ? "pause.fill" : "play.fill", size: 32, isPrimary: true, palette: playerPalette) {
                audioEngine.togglePlayback()
            }

            PlayerIconButton(systemName: "forward.end", size: 26, isEnabled: audioEngine.canGoNext, palette: playerPalette) {
                audioEngine.goToNext()
            }

            PlayerIconButton(systemName: "ellipsis", size: 26, palette: playerPalette) {
            }
        }
        .frame(height: 72)
        .animation(PrydaMotion.smooth(duration: 0.2), value: audioEngine.isPlaying)
    }

    private var breadcrumb: String {
        guard let file = audioEngine.currentFile else {
            return "PRYDA PLAYER"
        }

        guard let folder = displayFolderName(for: file) else {
            return file.isMix ? "MIXES" : "TRACKS"
        }

        return "\(file.isMix ? "MIXES" : "TRACKS") · \(folder.uppercased())"
    }

    private var metaLine: String {
        audioEngine.currentFile?.displayArtistEventName ?? "Eric Prydz"
    }

    private var histogramSeed: Int {
        audioEngine.currentFile?.filename.unicodeScalars.reduce(17) { partial, scalar in
            partial &+ Int(scalar.value)
        } ?? 17
    }

    private func displayFolderName(for file: AudioFile) -> String? {
        let folder = file.parentFolder.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !folder.isEmpty, folder != "/" else {
            return nil
        }

        return folder
    }
}

private struct PlayerIconButton: View {
    let systemName: String
    let size: CGFloat
    var isPrimary = false
    var isEnabled = true
    let palette: PrydaPalette
    var isActive = false
    var accessibilityLabel: String? = nil
    var accessibilityValue: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: systemName)
                    .font(.system(size: size, weight: .light))
                    .symbolRenderingMode(.hierarchical)

                Circle()
                    .fill(palette.accent)
                    .frame(width: 4, height: 4)
                    .opacity(isActive ? 1 : 0)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(foregroundColor)
        .opacity(isEnabled ? 1 : 0.28)
        .disabled(!isEnabled)
        .accessibilityLabel(accessibilityLabel ?? systemName)
        .accessibilityValue(accessibilityValue ?? "")
    }

    private var foregroundColor: Color {
        if isPrimary {
            return palette.accent.opacity(0.95)
        }

        return isActive ? palette.accent.opacity(0.95) : palette.accent.opacity(0.58)
    }
}

private struct HistogramSeekBand: View {
    let currentTime: Double
    let duration: Double
    let isScrubbing: Bool
    let histogramState: HistogramLibrary.CurrentTrackState
    let palette: PrydaPalette
    let timeColor: Color
    let onScrubChanged: (Double) -> Void
    let onScrubEnded: (Double) -> Void
    @State private var activeScrubTime: Double?

    var body: some View {
        VStack(spacing: 15) {
            GeometryReader { proxy in
                let width = max(proxy.size.width, 1)
                let displayedTime = activeScrubTime ?? currentTime
                let progress = progress(for: displayedTime)
                let playheadX = min(max(progress * width, 0), width)
                let zoomScale: CGFloat = isScrubbing ? 3 : 1
                let histogramOffset = isScrubbing ? playheadX * -2 : 0

                ZStack(alignment: .bottomLeading) {
                    histogramLayer(
                        width: width,
                        progress: progress,
                        zoomScale: zoomScale,
                        histogramOffset: histogramOffset
                    )

                    Rectangle()
                        .fill(isScrubbing ? palette.accent : PrydaTheme.inkDim)
                        .frame(width: isScrubbing ? 1.5 : 1, height: isScrubbing ? 88 : 68)
                        .shadow(color: palette.accent.opacity(isScrubbing ? 0.75 : 0), radius: 14)
                        .offset(x: playheadX)
                        .animation(isScrubbing ? nil : PrydaMotion.smooth(duration: 0.28), value: playheadX)

                    if isScrubbing {
                        let labelWidth: CGFloat = 64
                        let alignment = labelAlignment(playheadX: playheadX, width: width, labelWidth: labelWidth)
                        Text(displayedTime.formattedClock)
                            .font(.system(size: 22, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.accentSecondary)
                            .frame(width: labelWidth, alignment: alignment)
                            .offset(
                                x: labelOffset(playheadX: playheadX, width: width, labelWidth: labelWidth),
                                y: -98
                            )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let boundedX = min(max(value.location.x, 0), width)
                            let nextTime = time(for: boundedX, width: width)
                            activeScrubTime = nextTime
                            onScrubChanged(nextTime)
                        }
                        .onEnded { value in
                            let boundedX = min(max(value.location.x, 0), width)
                            let nextTime = time(for: boundedX, width: width)
                            activeScrubTime = nextTime
                            onScrubEnded(nextTime)
                            activeScrubTime = nil
                        }
                )
            }
            .frame(height: isScrubbing ? 130 : 86)
            .padding(.top, isScrubbing ? 22 : 0)
            .animation(PrydaMotion.smooth(duration: 0.22), value: isScrubbing)

            HStack {
                Text(currentTime.formattedClock)
                Spacer()
                Text("-\((duration - currentTime).formattedClock)")
            }
            .font(.system(size: 10.5, weight: .regular, design: .monospaced))
            .tracking(0.8)
            .foregroundStyle(timeColor)
            .opacity(isScrubbing ? 0 : 1)
            .animation(PrydaMotion.smooth(duration: 0.2), value: isScrubbing)
        }
    }

    private func time(for xPosition: CGFloat, width: CGFloat) -> Double {
        let boundedX = min(max(xPosition, 0), width)
        return Double(boundedX / width) * duration
    }

    private func progress(for time: Double) -> Double {
        min(max(time / max(duration, 1), 0), 1)
    }

    @ViewBuilder
    private func histogramLayer(
        width: CGFloat,
        progress: Double,
        zoomScale: CGFloat,
        histogramOffset: CGFloat
    ) -> some View {
        switch histogramState {
        case .ready(let histogram):
            let barCount = isScrubbing ? 168 : 80
            let bandHeight: CGFloat = isScrubbing ? 78 : 58
            let drawingWidth = width * zoomScale
            HistogramDots(
                progress: progress,
                bars: histogram.displayBars(barCount: barCount),
                isScrubbing: isScrubbing,
                palette: palette,
                drawingWidth: drawingWidth,
                bandHeight: bandHeight
            )
            .offset(x: histogramOffset)
            .frame(width: width, height: bandHeight, alignment: .leading)
            .clipped()
            .animation(PrydaMotion.smooth(duration: 0.28), value: isScrubbing)
        case .loading:
            HistogramStatusBand(message: "Loading histogram...", palette: palette)
        case .unavailable:
            HistogramStatusBand(message: "Histogram unavailable", palette: palette)
        case .idle:
            HistogramStatusBand(message: nil, palette: palette)
        }
    }

    private func labelOffset(playheadX: CGFloat, width: CGFloat, labelWidth: CGFloat) -> CGFloat {
        if playheadX < labelWidth / 2 {
            return 0
        }
        if playheadX > width - labelWidth / 2 {
            return width - labelWidth
        }
        return playheadX - labelWidth / 2
    }

    private func labelAlignment(playheadX: CGFloat, width: CGFloat, labelWidth: CGFloat) -> Alignment {
        if playheadX < labelWidth / 2 {
            return .leading
        }
        if playheadX > width - labelWidth / 2 {
            return .trailing
        }
        return .center
    }
}

private struct HistogramDots: View {
    let progress: Double
    let bars: [RenderedHistogramBar]
    let isScrubbing: Bool
    let palette: PrydaPalette
    let drawingWidth: CGFloat
    let bandHeight: CGFloat

    private static let dotSize: CGFloat = 2
    private static let dotStep: CGFloat = 4
    private static let bottomInset: CGFloat = 2

    var body: some View {
        Canvas { context, size in
            let count = bars.count
            guard count > 0 else { return }

            let slot = size.width / CGFloat(count)
            let usableHeight = max(size.height - Self.bottomInset - Self.dotSize, Self.dotStep)
            let maxRows = max(1, Int(usableHeight / Self.dotStep) + 1)
            let headIndex = Int((Double(count) * progress).rounded(.down))

            let dotLow = Color(red: palette.dotLow.red, green: palette.dotLow.green, blue: palette.dotLow.blue)
            let dotHigh = Color(red: palette.dotHigh.red, green: palette.dotHigh.green, blue: palette.dotHigh.blue)

            let futureColor: Color = isScrubbing ? dotLow.opacity(0.55) : dotLow.opacity(0.40)
            let pastColor: Color = isScrubbing ? dotHigh.opacity(0.95) : palette.accent.opacity(0.75)

            for index in 0..<count {
                let centerX = (CGFloat(index) + 0.5) * slot
                let intensity = max(0.05, min(1, Double(bars[index].spike)))
                let rows = max(1, Int((Double(maxRows) * intensity).rounded()))
                let isPast = index < headIndex
                let color = isPast ? pastColor : futureColor

                for row in 0..<rows {
                    let originY = size.height - Self.bottomInset - Self.dotSize - CGFloat(row) * Self.dotStep
                    let rect = CGRect(
                        x: centerX - Self.dotSize / 2,
                        y: originY,
                        width: Self.dotSize,
                        height: Self.dotSize
                    )
                    context.fill(Path(ellipseIn: rect), with: .color(color))
                }
            }
        }
        .frame(width: drawingWidth, height: bandHeight)
    }
}

private struct HistogramStatusBand: View {
    let message: String?
    let palette: PrydaPalette

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Rectangle()
                .fill(PrydaTheme.ink.opacity(0.08))
                .frame(height: 1)
                .frame(maxHeight: .infinity, alignment: .bottom)

            if let message {
                Text(message)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .tracking(0.6)
                    .foregroundStyle(palette.accent.opacity(0.72))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(height: 78)
    }
}

private struct AnimatedSphereView: View {
    let palette: PrydaPalette
    let isPlaying: Bool
    let isDimmed: Bool
    private let points = SpherePoint.make(count: 2_200)
    @State private var spinMotion = PrydaRotationalMotionState()

    private var sphereScale: CGFloat {
        isPlaying ? 1 : 0.8
    }

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { _ in
                Canvas { canvasContext, size in
                    let scale = min(size.width, size.height) * 0.44
                    let center = CGPoint(x: size.width / 2, y: size.height * 0.445)
                    let dim = isDimmed ? 0.4 : 1

                    drawHalo(in: canvasContext, size: size, center: center, scale: scale, dim: dim)
                }
            }
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                Canvas { canvasContext, size in
                    let time = spinMotion.accumulatedTime
                    let scale = min(size.width, size.height) * 0.44
                    let center = CGPoint(x: size.width / 2, y: size.height * 0.445)
                    let dim = isDimmed ? 0.4 : 1

                    drawDots(in: canvasContext, time: time, center: center, scale: scale, dim: dim)
                }
                .onAppear {
                    advanceSpin(to: context.date.timeIntervalSinceReferenceDate)
                }
                .onChange(of: context.date) { _, newDate in
                    advanceSpin(to: newDate.timeIntervalSinceReferenceDate)
                }
            }
            .scaleEffect(sphereScale)
            .animation(PrydaMotion.playerState, value: sphereScale)
        }
        .onAppear {
            spinMotion.initialize(isPlaying: isPlaying, now: Date.timeIntervalSinceReferenceDate)
        }
        .onChange(of: isPlaying) { _, playing in
            spinMotion.setPlaying(playing, now: Date.timeIntervalSinceReferenceDate)
        }
    }

    private func advanceSpin(to currentReferenceTime: TimeInterval) {
        spinMotion.advance(to: currentReferenceTime)
    }

    private func drawHalo(in context: GraphicsContext, size: CGSize, center: CGPoint, scale: CGFloat, dim: Double) {
        let gradient = Gradient(stops: [
            .init(color: palette.halo.opacity(0.42 * dim), location: 0),
            .init(color: palette.halo.opacity(0.12 * dim), location: 0.45),
            .init(color: palette.halo.opacity(0), location: 1)
        ])
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .radialGradient(
                gradient,
                center: center,
                startRadius: scale * 0.15,
                endRadius: scale * 2
            )
        )
    }

    private func drawDots(in context: GraphicsContext, time: TimeInterval, center: CGPoint, scale: CGFloat, dim: Double) {
        let yaw = time * 0.32
        let pitch = -0.16
        let cy = cos(yaw)
        let sy = sin(yaw)
        let cp = cos(pitch)
        let sp = sin(pitch)
        let phase = time * 1.2

        for point in points {
            let x1 = point.x * cy + point.z * sy
            let z1 = -point.x * sy + point.z * cy
            let y2 = point.y * cp - z1 * sp
            let z2 = point.y * sp + z1 * cp
            let depth = (z2 + 1.2) / 2.2
            let isFront = z2 > -0.05
            let twinkle = 0.85 + 0.15 * sin(phase + point.phase)
            let alphaBase = isFront ? 0.20 + depth * 0.55 : 0.05 + depth * 0.08
            let alpha = max(0, min(1, alphaBase * twinkle * dim * 0.85))
            let mix = (point.y + 1) * 0.5
            let color = Color(
                red: palette.dotLow.red * (1 - mix) + palette.dotHigh.red * mix,
                green: palette.dotLow.green * (1 - mix) + palette.dotHigh.green * mix,
                blue: palette.dotLow.blue * (1 - mix) + palette.dotHigh.blue * mix
            )
            let dotSize = CGFloat(1.4 + depth * 1.8)
            let rect = CGRect(
                x: center.x + x1 * Double(scale) - Double(dotSize / 2),
                y: center.y + y2 * Double(scale) - Double(dotSize / 2),
                width: dotSize,
                height: dotSize
            )

            context.fill(Path(rect), with: .color(color.opacity(alpha)))
        }
    }
}

private struct SpherePoint: Sendable {
    let x: Double
    let y: Double
    let z: Double
    let phase: Double

    static func make(count: Int) -> [SpherePoint] {
        let phi = Double.pi * (sqrt(5) - 1)
        return (0..<count).map { index in
            let y = 1 - (Double(index) / Double(count - 1)) * 2
            let radius = sqrt(1 - y * y)
            let theta = phi * Double(index)
            return SpherePoint(
                x: cos(theta) * radius,
                y: y,
                z: sin(theta) * radius,
                phase: seededPhase(index: index)
            )
        }
    }

    private static func seededPhase(index: Int) -> Double {
        let value = sin(Double(index * 12_989 + 91_337)) * 43_758.5453
        return (value - floor(value)) * Double.pi * 2
    }
}

private struct PlayerVignette: View {
    var body: some View {
        ZStack {
            RadialGradient(
                colors: [
                    .black.opacity(0),
                    .black.opacity(0),
                    .black.opacity(0.45),
                    .black.opacity(0.85)
                ],
                center: .center,
                startRadius: 120,
                endRadius: 430
            )

            LinearGradient(
                colors: [
                    .black.opacity(0.35),
                    .black.opacity(0),
                    .black.opacity(0),
                    .black.opacity(0.7)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .allowsHitTesting(false)
    }
}
