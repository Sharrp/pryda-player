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

    static func smooth(duration: Double) -> Animation {
        .easeInOut(duration: duration)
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
