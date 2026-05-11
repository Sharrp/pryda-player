import SwiftUI

struct AutoScrollingText: View {
    let text: String
    var font: Font
    var foregroundStyle = PrydaTheme.ink
    var lineHeight: CGFloat = 24
    var pauseDuration: Duration = .seconds(1.6)
    var pointsPerSecond: Double = 62
    var leadingInset: CGFloat = 0

    @State private var textWidth: CGFloat = 0
    @State private var containerWidth: CGFloat = 0
    @State private var offset: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Text(text)
                    .font(font)
                    .lineLimit(1)
                    .foregroundStyle(foregroundStyle)
                    .fixedSize(horizontal: true, vertical: false)
                    .offset(x: leadingInset + offset)
                    .background {
                        GeometryReader { textProxy in
                            Color.clear
                                .onAppear {
                                    textWidth = textProxy.size.width
                                }
                                .onChange(of: textProxy.size.width) { _, newValue in
                                    textWidth = newValue
                                }
                        }
                    }
            }
                .frame(width: proxy.size.width, height: lineHeight, alignment: .leading)
                .clipped()
                .onAppear {
                    containerWidth = proxy.size.width
                }
                .onChange(of: proxy.size.width) { _, newValue in
                    containerWidth = newValue
                }
        }
        .frame(height: lineHeight)
        .onChange(of: text) { _, _ in
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                offset = 0
            }
            textWidth = 0
        }
        .onChange(of: scrollDistance) { _, newValue in
            guard newValue <= 1 else { return }
            offset = 0
        }
        .task(id: scrollKey) {
            await runAnimationLoop()
        }
        .accessibilityLabel(text)
    }

    private var scrollKey: String {
        "\(text)|\(Int(scrollDistance.rounded()))"
    }

    private var scrollDistance: CGFloat {
        max(textWidth + leadingInset - containerWidth, 0)
    }

    @MainActor
    private func runAnimationLoop() async {
        offset = 0

        guard textWidth > 0, containerWidth > 0, scrollDistance > 1 else {
            return
        }

        while !Task.isCancelled {
            try? await Task.sleep(for: pauseDuration)
            guard !Task.isCancelled else { return }

            let distance = scrollDistance
            let duration = min(max(Double(distance) / pointsPerSecond, 2.2), 7.5)
            withAnimation(PrydaMotion.smooth(duration: duration)) {
                offset = -distance
            }

            try? await Task.sleep(for: .seconds(duration))
            try? await Task.sleep(for: pauseDuration)
            guard !Task.isCancelled else { return }

            withAnimation(PrydaMotion.smooth(duration: 0.28)) {
                offset = 0
            }

            try? await Task.sleep(for: .seconds(0.28))
        }
    }
}
