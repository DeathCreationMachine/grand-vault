import SwiftUI

/// Grand Vault visual system, unslopped.
///
/// Direction: a parking structure at night — asphalt, painted bay lines,
/// instrument cluster, VIN plate. Precise, nocturnal, matter-of-fact.
/// Chrome stays quiet on one ink neutral ramp; colour lives in the camera
/// viewport / car photo and in the scan result. One accent: streetlight
/// amber. Signature: parking-bay corner brackets and mono plate data.
///
/// Design pass follows "unslop" by Damir Sokolovsky (@heydamir),
/// CC BY 4.0 — https://github.com/heydamir/unslop
enum Theme {
    // MARK: Ink neutral ramp (tokens.md, dark ink)
    static let bg = Color(red: 0.043, green: 0.051, blue: 0.078)          // #0B0D14
    static let card = Color(red: 0.067, green: 0.078, blue: 0.110)        // #11141C
    static let raised = Color(red: 0.102, green: 0.118, blue: 0.157)      // #1A1E28
    static let hairline = Color.white.opacity(0.08)
    static let textPrimary = Color(red: 0.933, green: 0.941, blue: 0.961) // #EEF0F5
    static let textSecondary = Color(red: 0.639, green: 0.663, blue: 0.722) // #A3A9B8
    static let textMuted = Color(red: 0.478, green: 0.510, blue: 0.588)   // #7A8296

    // MARK: One accent — streetlight amber.
    // #F0A832 on #0B0D14 is ~8.6:1; dark text on amber is ~8.4:1.
    static let accent = Color(red: 0.941, green: 0.659, blue: 0.196)      // #F0A832
    static let onAccent = Color(red: 0.078, green: 0.059, blue: 0.020)    // #140F05
    static let onPrimary = Color(red: 0.043, green: 0.051, blue: 0.078)   // dark text on off-white

    // MARK: Semantic, toned down to sit inside the ramp
    static let success = Color(red: 0.298, green: 0.765, blue: 0.541)     // #4CC38A
    static let danger = Color(red: 0.898, green: 0.282, blue: 0.302)      // #E5484D

    // MARK: Medal rank numerals only (never filled badges)
    static let medalGold = accent
    static let medalSilver = Color(red: 0.722, green: 0.761, blue: 0.812) // #B8C2CF
    static let medalBronze = Color(red: 0.729, green: 0.498, blue: 0.337) // #BA7F56

    // MARK: Spacing (4pt grid) and radius
    static let pagePadding: CGFloat = 20
    static let cardPadding: CGFloat = 16
    static let controlRadius: CGFloat = 12
    static let cardRadius: CGFloat = 16
    static let sheetRadius: CGFloat = 20

    // MARK: Motion — one ease-out curve
    static func easeOut(_ duration: Double = 0.24) -> Animation {
        .timingCurve(0.22, 1, 0.36, 1, duration: duration)
    }

    // MARK: Type — SF Pro, regular/medium, semibold only for rare emphasis.
    // SF Mono for plate-like data: alias, values, counts, stats.
    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    /// One money format everywhere: $48,210
    static func money(_ value: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        return "$" + (f.string(from: NSNumber(value: value)) ?? "\(value)")
    }

    /// $31.4M / $812k — leaderboard rows only, where full figures
    /// would crowd the column. Same mono face as every other figure.
    static func moneyShort(_ value: Int) -> String {
        if value >= 1_000_000 {
            let m = Double(value) / 1_000_000
            return m >= 10 ? String(format: "$%.1fM", m) : String(format: "$%.2fM", m)
        }
        if value >= 1_000 { return "$\(value / 1_000)k" }
        return "$\(value)"
    }
}

extension View {
    /// Quiet card: surface step + hairline. No shadow, no glow.
    func cardSurface(radius: CGFloat = Theme.cardRadius) -> some View {
        background(RoundedRectangle(cornerRadius: radius).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(Theme.hairline, lineWidth: 1))
    }

    func raisedSurface(radius: CGFloat = Theme.controlRadius) -> some View {
        background(RoundedRectangle(cornerRadius: radius).fill(Theme.raised))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(Theme.hairline, lineWidth: 1))
    }
}

/// Press feedback: a tiny scale down, nothing else.
struct PressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(Theme.easeOut(0.15), value: configuration.isPressed)
    }
}
