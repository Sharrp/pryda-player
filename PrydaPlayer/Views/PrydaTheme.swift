import SwiftUI

enum PrydaTheme {
    static let background = Color(red: 0.024, green: 0.027, blue: 0.039)
    static let surface = Color(red: 0.055, green: 0.063, blue: 0.082)
    static let ink = Color(red: 0.961, green: 0.945, blue: 0.902)
    static let inkDim = ink.opacity(0.56)
    static let inkFaint = ink.opacity(0.22)
    static let pausedInk = Color(red: 0.58, green: 0.58, blue: 0.58)
    static let pausedInkDim = Color(red: 0.42, green: 0.42, blue: 0.42)
    static let accent = Color(red: 0.812, green: 0.918, blue: 1.0)
    static let accentSecondary = Color(red: 0.494, green: 0.753, blue: 1.0)
    static let halo = Color(red: 0.275, green: 0.51, blue: 0.86)
    static let pausedPalette = PrydaPalette(
        accent: pausedInk,
        accentSecondary: pausedInkDim,
        halo: pausedInkDim,
        dotLow: RGBColor(red: 0.50, green: 0.50, blue: 0.50),
        dotHigh: RGBColor(red: 0.78, green: 0.78, blue: 0.78)
    )

    static func palette(for seed: Int) -> PrydaPalette {
        let palettes = [
            PrydaPalette(
                accent: Color(red: 0.812, green: 0.918, blue: 1.0),
                accentSecondary: Color(red: 0.494, green: 0.753, blue: 1.0),
                halo: Color(red: 0.275, green: 0.51, blue: 0.86),
                dotLow: RGBColor(red: 0.70, green: 0.86, blue: 1.0),
                dotHigh: RGBColor(red: 0.90, green: 0.94, blue: 1.0)
            ),
            PrydaPalette(
                accent: Color(red: 1.0, green: 0.34, blue: 0.40),
                accentSecondary: Color(red: 0.38, green: 0.50, blue: 1.0),
                halo: Color(red: 0.86, green: 0.16, blue: 0.27),
                dotLow: RGBColor(red: 1.0, green: 0.35, blue: 0.43),
                dotHigh: RGBColor(red: 0.43, green: 0.55, blue: 1.0)
            ),
            PrydaPalette(
                accent: Color(red: 0.73, green: 0.95, blue: 0.91),
                accentSecondary: Color(red: 0.31, green: 0.80, blue: 0.71),
                halo: Color(red: 0.24, green: 0.78, blue: 0.78),
                dotLow: RGBColor(red: 0.70, green: 0.90, blue: 0.94),
                dotHigh: RGBColor(red: 0.94, green: 1.0, blue: 0.98)
            ),
            PrydaPalette(
                accent: Color(red: 1.0, green: 0.70, blue: 0.31),
                accentSecondary: Color(red: 1.0, green: 0.35, blue: 0.18),
                halo: Color(red: 0.94, green: 0.39, blue: 0.12),
                dotLow: RGBColor(red: 1.0, green: 0.78, blue: 0.47),
                dotHigh: RGBColor(red: 1.0, green: 0.35, blue: 0.20)
            )
        ]
        return palettes[abs(seed) % palettes.count]
    }
}

enum PrydaMotion {
    static let playerStateDuration = 0.23
    static let playerState = Animation.easeInOut(duration: playerStateDuration)

    static func playerStateProgress(elapsed: Double) -> Double {
        let t = min(max(elapsed / playerStateDuration, 0), 1)
        if t < 0.5 {
            return 2 * t * t
        }

        return 1 - pow(-2 * t + 2, 2) / 2
    }

    static func smooth(duration: Double) -> Animation {
        .easeInOut(duration: duration)
    }
}

struct PrydaRotationalMotionState {
    var accumulatedTime: TimeInterval = 0
    var lastSampleReferenceTime: TimeInterval?
    var transitionStartReferenceTime: TimeInterval?
    var transitionFromVelocity: Double = 0
    var transitionToVelocity: Double = 0
    var settledVelocity: Double = 0

    mutating func initialize(isPlaying: Bool, now: TimeInterval) {
        let velocity = isPlaying ? 1.0 : 0.0
        accumulatedTime = 0
        lastSampleReferenceTime = now
        transitionStartReferenceTime = nil
        transitionFromVelocity = velocity
        transitionToVelocity = velocity
        settledVelocity = velocity
    }

    mutating func setPlaying(_ isPlaying: Bool, now: TimeInterval) {
        advance(to: now)
        let currentVelocity = velocity(at: now)
        transitionStartReferenceTime = now
        transitionFromVelocity = currentVelocity
        transitionToVelocity = isPlaying ? 1.0 : 0.0
        settledVelocity = transitionToVelocity
    }

    mutating func advance(to now: TimeInterval) {
        guard let lastSampleReferenceTime else {
            self.lastSampleReferenceTime = now
            return
        }

        let delta = max(0, now - lastSampleReferenceTime)
        let startVelocity = velocity(at: lastSampleReferenceTime)
        let endVelocity = velocity(at: now)
        accumulatedTime += delta * ((startVelocity + endVelocity) * 0.5)
        self.lastSampleReferenceTime = now

        if let transitionStartReferenceTime,
           now - transitionStartReferenceTime >= PrydaMotion.playerStateDuration {
            self.transitionStartReferenceTime = nil
            transitionFromVelocity = settledVelocity
            transitionToVelocity = settledVelocity
        }
    }

    func velocity(at now: TimeInterval) -> Double {
        guard let transitionStartReferenceTime else {
            return settledVelocity
        }

        let progress = PrydaMotion.playerStateProgress(elapsed: now - transitionStartReferenceTime)
        return transitionFromVelocity + (transitionToVelocity - transitionFromVelocity) * progress
    }
}

extension ShapeStyle where Self == Color {
    static var prydaBackground: Color { PrydaTheme.background }
    static var prydaInk: Color { PrydaTheme.ink }
    static var prydaAccent: Color { PrydaTheme.accent }
}

struct PrydaPalette {
    let accent: Color
    let accentSecondary: Color
    let halo: Color
    let dotLow: RGBColor
    let dotHigh: RGBColor
}

struct RGBColor {
    let red: Double
    let green: Double
    let blue: Double
}
