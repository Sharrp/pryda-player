import SwiftUI

struct NowPlayingView: View {
    @Environment(\.dismiss) private var dismiss

    @Bindable var audioEngine: AudioEngine
    @Bindable var histogramLibrary: HistogramLibrary
    @State private var scrubPosition: Double = 0
    @State private var isScrubbing = false
    @State private var isPresentingTrackDetails = false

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

            AnimatedSphereView(
                palette: playerPalette,
                isPlaying: audioEngine.isPlaying,
                isDimmed: isScrubbing,
                beatMap: histogramLibrary.currentBeatMap,
                clock: audioEngine.playbackClock
            )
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
                        indexProgress: histogramLibrary.indexProgress,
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
        HStack(spacing: 0) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 19, weight: .light))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .foregroundStyle(secondaryTextColor)

            Spacer(minLength: 0)

            Color.clear
                .frame(width: 36, height: 36)
        }
        .overlay {
            if let queueLabel {
                Text(queueLabel)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .tracking(2.2)
                    .foregroundStyle(secondaryTextColor)
                    .lineLimit(1)
                    .accessibilityLabel("Queue position \(queueLabel)")
            }
        }
    }

    private var queueLabel: String? {
        guard let position = audioEngine.queuePosition, audioEngine.queueCount > 1 else {
            return nil
        }

        return "\(position) of \(audioEngine.queueCount)"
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

            PlayerIconButton(
                systemName: "ellipsis",
                size: 26,
                isEnabled: audioEngine.currentFile != nil,
                palette: playerPalette,
                accessibilityLabel: "Track details"
            ) {
                isPresentingTrackDetails = true
            }
            .popover(isPresented: $isPresentingTrackDetails) {
                if let file = audioEngine.currentFile {
                    TrackDetailsPopover(file: file, beatMap: histogramLibrary.currentBeatMap)
                        .presentationCompactAdaptation(.popover)
                }
            }
        }
        .frame(height: 72)
        .animation(PrydaMotion.smooth(duration: 0.2), value: audioEngine.isPlaying)
    }

    private var metaLine: String {
        audioEngine.currentFile?.displayArtistEventName ?? "Eric Prydz"
    }

    private var histogramSeed: Int {
        audioEngine.currentFile?.filename.unicodeScalars.reduce(17) { partial, scalar in
            partial &+ Int(scalar.value)
        } ?? 17
    }

}

/// Debug readout for how the filename parser and `released.txt` classified the current track.
/// Quiet "still working out the beat" hint. The sphere drifts until analysis lands, so without
/// this there is no way to tell a melodic section from an unanalysed one.
private struct TrackDetailsPopover: View {
    let file: AudioFile
    let beatMap: TrackBeatMap?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            row("Released", file.isReleased ? "yes" : "no")
            row("Tempo", beatMap.map { String(format: "%.2f BPM", $0.bpm) } ?? "not analysed")
            row("Artist", file.artistName ?? "—")
            row("Title", file.titleName)
            row("Source", file.eventName ?? "—")
            row("Track no.", file.trackNumber.map(String.init) ?? "—")
            row("Mix", file.isMix ? "yes" : "no")

            Text(file.relativePath)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(PrydaTheme.inkDim.opacity(0.8))
                .textSelection(.enabled)
                .padding(.top, 2)
        }
        .padding(16)
        .frame(minWidth: 260, alignment: .leading)
        .background(PrydaTheme.surface)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(PrydaTheme.inkDim)
                .frame(width: 74, alignment: .leading)

            Text(value)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(PrydaTheme.ink)
                .textSelection(.enabled)
        }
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
    let indexProgress: HistogramLibrary.IndexProgress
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
            .overlay(alignment: .bottomLeading) {
                // The run outlives this track's histogram, so the same indicator keeps reporting
                // it as a hairline rather than vanishing the moment the bars appear.
                if indexProgress.hasWork, !isScrubbing {
                    IndexingHairline(progress: indexProgress, palette: palette, width: width)
                }
            }
        case .loading:
            HistogramStatusBand(
                message: loadingMessage,
                fillFraction: indexProgress.currentFraction,
                palette: palette
            )
        case .unavailable:
            HistogramStatusBand(message: "Histogram unavailable", palette: palette)
        case .idle:
            HistogramStatusBand(message: nil, palette: palette)
        }
    }

    /// One line for the whole run. Beat detection is what the sphere waits on and what finishes
    /// first, so it gets said first; once this track has a grid the line switches to the
    /// library-wide histogram count.
    private var loadingMessage: String {
        switch indexProgress.phase {
        case .detectingBeats:
            return "Detecting beats..."
        case .buildingHistograms where indexProgress.hasWork:
            return "Histograms \(indexProgress.remaining) of \(indexProgress.total) left"
        case .buildingHistograms, .idle:
            return "Building histogram..."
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

/// Library-wide analysis progress, shown under a finished histogram. Two marks: how much of the
/// library is done, and how far the decode running right now has got.
private struct IndexingHairline: View {
    let progress: HistogramLibrary.IndexProgress
    let palette: PrydaPalette
    let width: CGFloat

    @State private var isPulsing = false

    private var headOpacity: Double {
        isPulsing ? 1 : 0.25
    }

    private var completedFraction: Double {
        guard progress.total > 0 else {
            return 0
        }
        return min(max(Double(progress.completed) / Double(progress.total), 0), 1)
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Rectangle()
                .fill(palette.accent.opacity(0.10))
                .frame(width: width, height: 1)

            Rectangle()
                .fill(palette.accent.opacity(0.45))
                .frame(width: width * completedFraction, height: 1)
                .animation(PrydaMotion.smooth(duration: 0.4), value: completedFraction)

            // At library scale one track is well under a pixel wide, so the decode in flight is a
            // moving head on the fill rather than a segment of it.
            if progress.running > 0 {
                Circle()
                    .fill(palette.accentSecondary.opacity(0.9))
                    .frame(width: 3, height: 3)
                    .offset(x: max(width * completedFraction - 1.5, 0))
                    .opacity(headOpacity)
                    .onAppear { isPulsing = true }
                    .animation(PrydaMotion.smooth(duration: 0.4), value: completedFraction)
            }
        }
        .frame(height: 3)
        .offset(y: 3)
        .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: isPulsing)
        .accessibilityLabel("Analysing library, \(progress.remaining) of \(progress.total) left")
    }
}

private struct HistogramStatusBand: View {
    let message: String?
    var fillFraction: Double?
    let palette: PrydaPalette

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let fillFraction {
                GeometryReader { proxy in
                    Rectangle()
                        .fill(palette.accent.opacity(0.16))
                        .frame(width: proxy.size.width * min(max(fillFraction, 0), 1))
                        .animation(PrydaMotion.smooth(duration: 0.3), value: fillFraction)
                }
            }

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
    let beatMap: TrackBeatMap?
    let clock: PlaybackClock
    private let mesh = IcosphereMesh.make(subdivision: WireframeSphereParameters.meshSubdivision)
    @State private var pulseMotion = WireframePulseMotionState()

    private var sphereScale: CGFloat {
        isPlaying ? 1 : 0.8
    }

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { _ in
                Canvas { canvasContext, size in
                    let scale = min(size.width, size.height) * 0.46 * WireframeSphereParameters.scale
                    let center = CGPoint(x: size.width / 2, y: size.height * WireframeSphereParameters.verticalPosition)
                    let dim = isDimmed ? 0.4 : 1

                    drawHalo(
                        in: canvasContext,
                        size: size,
                        center: center,
                        scale: scale,
                        dim: dim,
                        dream: pulseMotion.dreamAmount
                    )
                }
            }
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                Canvas { canvasContext, size in
                    let matrix = pulseMotion.displayMatrix
                    let scale = min(size.width, size.height) * 0.46 * WireframeSphereParameters.scale
                    let center = CGPoint(x: size.width / 2, y: size.height * WireframeSphereParameters.verticalPosition)
                    let dim = isDimmed ? 0.4 : 1
                    let hostTime = context.date.timeIntervalSinceReferenceDate

                    let dream = pulseMotion.dreamAmount
                    if dream > 0.01 {
                        // Melodic: a soft bloom under the crisp lines, plus drifting sparks.
                        var glow = canvasContext
                        glow.addFilter(.blur(radius: 9))
                        glow.opacity = 0.55 * dream
                        drawWireframe(in: glow, matrix: matrix, center: center, scale: scale, dim: dim)

                        drawSparks(
                            in: canvasContext,
                            matrix: matrix,
                            center: center,
                            scale: scale,
                            dim: dim,
                            hostTime: hostTime,
                            dream: dream
                        )
                    }

                    drawWireframe(
                        in: canvasContext,
                        matrix: matrix,
                        center: center,
                        scale: scale,
                        dim: dim
                    )
                }
                .onChange(of: context.date) { _, newDate in
                    let hostTime = newDate.timeIntervalSinceReferenceDate
                    pulseMotion.advance(
                        hostTime: hostTime,
                        trackTime: clock.trackTime(at: hostTime),
                        beatMap: beatMap,
                        isPlaying: isPlaying
                    )
                }
            }
            .scaleEffect(sphereScale)
            .animation(PrydaMotion.playerState, value: sphereScale)
        }
    }

    private func drawHalo(
        in context: GraphicsContext,
        size: CGSize,
        center: CGPoint,
        scale: CGFloat,
        dim: Double,
        dream: Double
    ) {
        // Melodic sections get a wider, slightly lifted halo, arriving with the dream ramp. Beat
        // sections get none of it — brightness pulsing on every beat reads as strobing.
        let lift = 0.06 * dream
        let reach: CGFloat = 2 + 0.6 * dream
        let gradient = Gradient(stops: [
            .init(color: palette.halo.opacity((0.16 + lift) * dim), location: 0),
            .init(color: palette.halo.opacity((0.12 + lift * 0.6) * dim), location: 0.45),
            .init(color: palette.halo.opacity(0), location: 1)
        ])
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .radialGradient(
                gradient,
                center: center,
                startRadius: scale * 0.15,
                endRadius: scale * reach
            )
        )
    }

    /// Motes orbiting just outside the mesh, twinkling on their own cycles.
    private func drawSparks(
        in context: GraphicsContext,
        matrix: Matrix3,
        center: CGPoint,
        scale: CGFloat,
        dim: Double,
        hostTime: TimeInterval,
        dream: Double
    ) {
        var sparkContext = context
        sparkContext.addFilter(.blur(radius: 1.6))

        for index in 0..<WireframeSphereParameters.sparkCount {
            let u = seededUnit(seed: index * 7 + 1) * 2 - 1
            let theta = seededUnit(seed: index * 7 + 2) * Double.pi * 2
            let radius = sqrt(max(0, 1 - u * u))
            let orbit = 1.12 + seededUnit(seed: index * 7 + 3) * 0.34
            let point = matrix.applying(to: Vector3(
                x: radius * cos(theta) * orbit,
                y: u * orbit,
                z: radius * sin(theta) * orbit
            ))

            let rate = 0.35 + seededUnit(seed: index * 7 + 4) * 0.6
            let phase = seededUnit(seed: index * 7 + 5) * Double.pi * 2
            let twinkle = pow((sin(hostTime * rate + phase) + 1) / 2, 3)
            let depth = smoothstep((point.z + 1) * 0.5)
            let alpha = twinkle * (0.25 + 0.75 * depth) * dim * dream
            guard alpha > 0.03 else { continue }

            let dotSize = 1.6 + 2.6 * twinkle
            let position = projectedPoint(point, center: center, scale: scale)
            sparkContext.fill(
                Path(ellipseIn: CGRect(
                    x: position.x - dotSize / 2,
                    y: position.y - dotSize / 2,
                    width: dotSize,
                    height: dotSize
                )),
                with: .color(palette.accentSecondary.opacity(alpha))
            )
        }
    }

    private func drawWireframe(
        in context: GraphicsContext,
        matrix: Matrix3,
        center: CGPoint,
        scale: CGFloat,
        dim: Double
    ) {
        let rotated = mesh.vertices.map { matrix.applying(to: $0) }
        let strokeStyle = StrokeStyle(lineWidth: WireframeSphereParameters.lineWidth, lineCap: .round)

        for edge in mesh.edges {
            let start = rotated[edge.start]
            let end = rotated[edge.end]
            let fade = smoothstep((start.z + end.z) * 0.25 + 0.5)
            let alpha = (0.10 + 0.85 * fade) * dim
            let path = Path { path in
                path.move(to: projectedPoint(start, center: center, scale: scale))
                path.addLine(to: projectedPoint(end, center: center, scale: scale))
            }

            context.stroke(path, with: .color(edgeColor(fade: fade).opacity(alpha)), style: strokeStyle)
        }

        guard WireframeSphereParameters.vertexDot > 0.05 else { return }

        for vertex in rotated {
            let fade = smoothstep((vertex.z + 1) * 0.5)
            let alpha = (0.18 + 0.78 * fade) * dim
            guard alpha >= 0.04 else { continue }

            let size = WireframeSphereParameters.vertexDot * (0.7 + 0.6 * CGFloat(fade))
            let point = projectedPoint(vertex, center: center, scale: scale)
            let rect = CGRect(
                x: point.x - size / 2,
                y: point.y - size / 2,
                width: size,
                height: size
            )

            context.fill(Path(ellipseIn: rect), with: .color(edgeColor(fade: fade).opacity(alpha)))
        }
    }

    private func projectedPoint(_ vertex: Vector3, center: CGPoint, scale: CGFloat) -> CGPoint {
        CGPoint(
            x: center.x + CGFloat(vertex.x) * scale,
            y: center.y - CGFloat(vertex.y) * scale
        )
    }

    private func edgeColor(fade: Double) -> Color {
        let boundedFade = min(max(fade, 0), 1)
        return Color(
            red: palette.dotLow.red * (1 - boundedFade) + palette.dotHigh.red * boundedFade,
            green: palette.dotLow.green * (1 - boundedFade) + palette.dotHigh.green * boundedFade,
            blue: palette.dotLow.blue * (1 - boundedFade) + palette.dotHigh.blue * boundedFade
        )
    }

    private func smoothstep(_ value: Double) -> Double {
        let boundedValue = min(max(value, 0), 1)
        return boundedValue * boundedValue * (3 - 2 * boundedValue)
    }
}

private enum WireframeSphereParameters {
    static let meshSubdivision = 2
    static let lineWidth: CGFloat = 1.3
    static let vertexDot: CGFloat = 5.2
    static let beatsPerAxisChange = 8
    static let pulseStepRadians = 23 * Double.pi / 180
    static let pulseDuration: TimeInterval = 0.235
    /// Slow enough that a nine-minute breakdown never feels like it is spinning.
    static let fluidRadiansPerSecond = 5.5 * Double.pi / 180
    static let sparkCount = 16
    static let dreamFadeInSeconds: Double = 2.2
    static let verticalPosition: CGFloat = 0.445
    static let scale: CGFloat = 0.97
}

private struct Vector3: Sendable {
    let x: Double
    let y: Double
    let z: Double

    var normalized: Vector3 {
        let length = sqrt(x * x + y * y + z * z)
        guard length > 0 else {
            return Vector3(x: 0, y: 1, z: 0)
        }

        return Vector3(x: x / length, y: y / length, z: z / length)
    }

    static func + (lhs: Vector3, rhs: Vector3) -> Vector3 {
        Vector3(x: lhs.x + rhs.x, y: lhs.y + rhs.y, z: lhs.z + rhs.z)
    }
}

private struct Matrix3: Sendable {
    let values: [Double]

    static let identity = Matrix3(values: [
        1, 0, 0,
        0, 1, 0,
        0, 0, 1
    ])

    static func axisAngle(axis: Vector3, angle: Double) -> Matrix3 {
        let k = axis.normalized
        let c = cos(angle)
        let s = sin(angle)
        let oneMinusC = 1 - c

        return Matrix3(values: [
            c + k.x * k.x * oneMinusC,
            k.x * k.y * oneMinusC + k.z * s,
            k.x * k.z * oneMinusC - k.y * s,
            k.y * k.x * oneMinusC - k.z * s,
            c + k.y * k.y * oneMinusC,
            k.y * k.z * oneMinusC + k.x * s,
            k.z * k.x * oneMinusC + k.y * s,
            k.z * k.y * oneMinusC - k.x * s,
            c + k.z * k.z * oneMinusC
        ])
    }

    func applying(to vector: Vector3) -> Vector3 {
        Vector3(
            x: values[0] * vector.x + values[1] * vector.y + values[2] * vector.z,
            y: values[3] * vector.x + values[4] * vector.y + values[5] * vector.z,
            z: values[6] * vector.x + values[7] * vector.y + values[8] * vector.z
        )
    }

    func multiplied(by other: Matrix3) -> Matrix3 {
        var output = Array(repeating: 0.0, count: 9)
        for row in 0..<3 {
            for column in 0..<3 {
                output[row * 3 + column] =
                    values[row * 3] * other.values[column] +
                    values[row * 3 + 1] * other.values[3 + column] +
                    values[row * 3 + 2] * other.values[6 + column]
            }
        }

        return Matrix3(values: output)
    }
}

private struct IcosphereEdge: Hashable, Sendable {
    let start: Int
    let end: Int

    init(_ first: Int, _ second: Int) {
        start = min(first, second)
        end = max(first, second)
    }
}

private struct IcosphereMesh: Sendable {
    let vertices: [Vector3]
    let edges: [IcosphereEdge]

    static func make(subdivision: Int) -> IcosphereMesh {
        let t = (1 + sqrt(5)) / 2
        var vertices = [
            Vector3(x: -1, y: t, z: 0), Vector3(x: 1, y: t, z: 0),
            Vector3(x: -1, y: -t, z: 0), Vector3(x: 1, y: -t, z: 0),
            Vector3(x: 0, y: -1, z: t), Vector3(x: 0, y: 1, z: t),
            Vector3(x: 0, y: -1, z: -t), Vector3(x: 0, y: 1, z: -t),
            Vector3(x: t, y: 0, z: -1), Vector3(x: t, y: 0, z: 1),
            Vector3(x: -t, y: 0, z: -1), Vector3(x: -t, y: 0, z: 1)
        ].map(\.normalized)
        var faces = [
            [0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
            [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
            [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
            [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]
        ]

        for _ in 0..<max(0, subdivision) {
            var midpointCache: [IcosphereEdge: Int] = [:]

            func midpoint(_ first: Int, _ second: Int) -> Int {
                let edge = IcosphereEdge(first, second)
                if let cachedIndex = midpointCache[edge] {
                    return cachedIndex
                }

                vertices.append((vertices[first] + vertices[second]).normalized)
                let index = vertices.count - 1
                midpointCache[edge] = index
                return index
            }

            var nextFaces: [[Int]] = []
            nextFaces.reserveCapacity(faces.count * 4)

            for face in faces {
                let a = face[0]
                let b = face[1]
                let c = face[2]
                let ab = midpoint(a, b)
                let bc = midpoint(b, c)
                let ca = midpoint(c, a)
                nextFaces.append([a, ab, ca])
                nextFaces.append([b, bc, ab])
                nextFaces.append([c, ca, bc])
                nextFaces.append([ab, bc, ca])
            }

            faces = nextFaces
        }

        let edges = Set(faces.flatMap { face in
            [
                IcosphereEdge(face[0], face[1]),
                IcosphereEdge(face[1], face[2]),
                IcosphereEdge(face[2], face[0])
            ]
        }).sorted {
            if $0.start == $1.start {
                return $0.end < $1.end
            }

            return $0.start < $1.start
        }

        return IcosphereMesh(vertices: vertices, edges: edges)
    }
}

private struct WireframePulseMotionState {
    /// The sphere steps on the beat above `driveEnter` and drifts below `driveExit`. The switch
    /// is instant either way — a drop should land, not fade in — but the gap keeps a drive value
    /// hovering on the line from flapping every window.
    static let driveEnter: Float = 0.5
    static let driveExit: Float = 0.35

    private(set) var isStepping = false
    /// 0 = no dream treatment, 1 = full. Eases in over `dreamFadeInSeconds`, cuts to 0 instantly
    /// when the beat returns — a drop should land, but arriving in a breakdown should not slam.
    private(set) var dreamAmount: Double = 0
    private var committed = Matrix3.identity
    private var axis = Vector3(x: 0.18, y: 0.91, z: 0.37).normalized
    private var beatCount = 0
    private var activePulse: WireframePulse?
    private var lastBeatIndex: Int?
    private var lastHostTime: TimeInterval?
    private var fluidAngle: Double = 0
    private var fluidAxisPhase: Double = 0

    var displayMatrix: Matrix3 {
        if isStepping {
            guard let activePulse else {
                return committed
            }

            return Matrix3.axisAngle(axis: activePulse.axis, angle: activePulse.currentAngle)
                .multiplied(by: committed)
        }

        return Matrix3.axisAngle(axis: fluidAxis, angle: fluidAngle).multiplied(by: committed)
    }

    /// A slowly wandering axis, so continuous rotation never looks like a spinning globe.
    private var fluidAxis: Vector3 {
        Vector3(
            x: sin(fluidAxisPhase * 0.37) * 0.55,
            y: 0.82 + sin(fluidAxisPhase * 0.21) * 0.18,
            z: cos(fluidAxisPhase * 0.29) * 0.55
        ).normalized
    }

    mutating func advance(
        hostTime: TimeInterval,
        trackTime: TimeInterval,
        beatMap: TrackBeatMap?,
        isPlaying: Bool
    ) {
        let elapsed = min(max(hostTime - (lastHostTime ?? hostTime), 0), 0.25)
        lastHostTime = hostTime

        guard isPlaying else {
            return
        }

        // No analysis for this position yet: drift rather than step to a tempo we would only be
        // guessing. A provisional map covers only its prefix, so seeking past it must fall back.
        let analysed = beatMap.map { $0.covers(trackTime) } ?? false
        let drive = analysed ? (beatMap?.drive(at: trackTime) ?? 0) : 0
        let shouldStep = analysed && (isStepping ? drive >= Self.driveExit : drive >= Self.driveEnter)

        if shouldStep != isStepping {
            commitCurrentRotation()
            isStepping = shouldStep
            lastBeatIndex = nil
            if shouldStep {
                dreamAmount = 0
            }
        }

        if isStepping {
            advanceStepped(hostTime: hostTime, trackTime: trackTime, beatMap: beatMap)
        } else {
            fluidAngle += elapsed * WireframeSphereParameters.fluidRadiansPerSecond
            fluidAxisPhase += elapsed
            dreamAmount = min(dreamAmount + elapsed / WireframeSphereParameters.dreamFadeInSeconds, 1)
        }
    }

    private mutating func advanceStepped(
        hostTime: TimeInterval,
        trackTime: TimeInterval,
        beatMap: TrackBeatMap?
    ) {
        guard let beatMap, let beatIndex = beatMap.beatIndex(at: trackTime) else {
            return
        }

        // Aim at the *next* beat and start early enough that the rotation decelerates to rest
        // exactly as the beat lands, rather than starting to move once it has already passed.
        let targetBeat = beatIndex + 1
        guard beatMap.beats.indices.contains(targetBeat) else {
            return
        }

        let untilBeat = beatMap.beats[targetBeat] - trackTime
        if targetBeat != lastBeatIndex, untilBeat <= WireframeSphereParameters.pulseDuration {
            if activePulse != nil {
                commitCurrentRotation()
            }

            // A new axis every two bars: often enough to stay alive, rarely enough to feel phrased.
            if beatCount % WireframeSphereParameters.beatsPerAxisChange == 0 {
                axis = deterministicAxis(seed: beatCount / WireframeSphereParameters.beatsPerAxisChange)
            }

            let elapsedIntoPulse = max(WireframeSphereParameters.pulseDuration - untilBeat, 0)
            activePulse = WireframePulse(
                axis: axis,
                startReferenceTime: hostTime - elapsedIntoPulse,
                now: hostTime
            )
            beatCount += 1
            lastBeatIndex = targetBeat
        }

        if var pulse = activePulse {
            pulse.update(now: hostTime)
            if pulse.progress >= 1 {
                commitCurrentRotation()
            } else {
                activePulse = pulse
            }
        }

    }

    private mutating func commitCurrentRotation() {
        if let activePulse {
            committed = Matrix3.axisAngle(axis: activePulse.axis, angle: activePulse.currentAngle)
                .multiplied(by: committed)
            self.activePulse = nil
        }

        if fluidAngle != 0 {
            committed = Matrix3.axisAngle(axis: fluidAxis, angle: fluidAngle).multiplied(by: committed)
            fluidAngle = 0
        }
    }

    private func deterministicAxis(seed: Int) -> Vector3 {
        let u = seededUnit(seed: seed * 2) * 2 - 1
        let theta = seededUnit(seed: seed * 2 + 1) * Double.pi * 2
        let radius = sqrt(max(0, 1 - u * u))

        return Vector3(
            x: radius * cos(theta),
            y: u,
            z: radius * sin(theta)
        ).normalized
    }
}

private func seededUnit(seed: Int) -> Double {
    let value = sin(Double(seed * 12_989 + 91_337)) * 43_758.5453
    return value - floor(value)
}

private struct WireframePulse {
    let axis: Vector3
    let startReferenceTime: TimeInterval
    var progress: Double

    var currentAngle: Double {
        let ease = 1 - pow(1 - min(max(progress, 0), 1), 5)
        return ease * WireframeSphereParameters.pulseStepRadians
    }

    init(axis: Vector3, startReferenceTime: TimeInterval, now: TimeInterval) {
        self.axis = axis
        self.startReferenceTime = startReferenceTime
        progress = min(max((now - startReferenceTime) / WireframeSphereParameters.pulseDuration, 0), 1)
    }

    mutating func update(now: TimeInterval) {
        progress = min(max((now - startReferenceTime) / WireframeSphereParameters.pulseDuration, 0), 1)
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
