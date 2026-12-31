import SwiftUI

/// Grand Vault visual system (2026-12-16 rework).
///
/// Direction, per the owner's reference screenshots: deep navy/black,
/// mint primary, gold/amber secondary, cyan + pink accents, bold
/// heavy rounded numerals/headlines with tight tracking, glowing
/// chamfered-corner HUD cards, gradient ring on the centre scan
/// button. This deliberately reverses the previous quiet theme for
/// this app. Branding stays ours: parking-bracket logo mark,
/// "Grand Vault" wordmark, "Vice bonus" row label.
enum Theme {
    // MARK: Navy / black base
    static let bg = Color(red: 0.016, green: 0.043, blue: 0.086)          // #040B16
    static let barBg = Color(red: 0.012, green: 0.035, blue: 0.071)       // #030912
    static let card = Color(red: 0.035, green: 0.082, blue: 0.145)        // #091525
    static let navyCard = Color(red: 0.027, green: 0.071, blue: 0.133)    // #071222
    static let raised = Color(red: 0.063, green: 0.122, blue: 0.204)      // #101F34
    static let pillBg = Color(red: 0.020, green: 0.055, blue: 0.102).opacity(0.88)
    static let hairline = Color(red: 0.35, green: 0.75, blue: 0.90).opacity(0.16)
    static let textPrimary = Color.white
    static let textSecondary = Color(red: 0.741, green: 0.812, blue: 0.878) // #BDCF E0
    static let textMuted = Color(red: 0.510, green: 0.600, blue: 0.702)   // #8299B3

    // MARK: Accents
    static let mint = Color(red: 0.373, green: 0.949, blue: 0.714)        // #5FF2B6
    static let mintDim = Color(red: 0.616, green: 0.722, blue: 0.678)     // #9DB8AD
    static let gold = Color(red: 0.965, green: 0.714, blue: 0.243)        // #F6B63E
    static let goldPale = Color(red: 0.949, green: 0.851, blue: 0.561)    // #F2D98F
    static let cyan = Color(red: 0.302, green: 0.859, blue: 0.949)        // #4DDBF2
    static let pink = Color(red: 0.961, green: 0.541, blue: 0.769)        // #F58AC4
    static let flame = Color(red: 0.973, green: 0.494, blue: 0.153)       // #F87E27
    static let streakBrown = Color(red: 0.145, green: 0.075, blue: 0.035) // #251309

    /// Legacy token names kept so every screen picks up the new theme:
    /// accent is now gold, success is mint.
    static let accent = gold
    static let onAccent = Color(red: 0.078, green: 0.051, blue: 0.008)
    static let onPrimary = Color(red: 0.016, green: 0.078, blue: 0.055)   // dark on mint
    static let success = mint
    static let danger = Color(red: 0.961, green: 0.396, blue: 0.439)      // #F56570

    static let medalGold = gold
    static let medalSilver = Color(red: 0.780, green: 0.831, blue: 0.886)
    static let medalBronze = Color(red: 0.855, green: 0.576, blue: 0.361)

    static let ringGradient = AngularGradient(
        colors: [cyan, Color(red: 0.435, green: 0.553, blue: 0.961), pink, cyan],
        center: .center, startAngle: .degrees(-90), endAngle: .degrees(270))
    static let goldGradient = LinearGradient(
        colors: [goldPale, gold, Color(red: 0.851, green: 0.510, blue: 0.122)],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    // MARK: Spacing / radius
    static let pagePadding: CGFloat = 20
    /// Extra scroll breathing room only. Native TabView already
    /// insets content for the tab bar — a large value here shrinks
    /// every tab into a square with a black dead area below.
    static let tabClearance: CGFloat = 24
    /// Scanner only: original clearance that lifts the hold-to-scan
    /// button fully above the floating tab bar. The square-fix
    /// lowered tabClearance for scroll tabs and must not move this.
    static let scannerTabClearance: CGFloat = 104
    static let cardPadding: CGFloat = 16
    static let controlRadius: CGFloat = 14
    static let cardRadius: CGFloat = 18
    static let sheetRadius: CGFloat = 24

    static func easeOut(_ duration: Double = 0.24) -> Animation {
        .timingCurve(0.22, 1, 0.36, 1, duration: duration)
    }
    static func springy() -> Animation {
        .spring(response: 0.34, dampingFraction: 0.92)
    }

    // MARK: Type — heavy rounded display, bold UI text, mono plate data
    static func font(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight)
    }
    /// Condensed-feeling headline/number face: SF Rounded heavy.
    /// Pair with .tracking(L10n.tracking(-0.5)) at call sites for the tight look.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    /// Full money format: $369,375
    static func money(_ value: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        return "$" + (f.string(from: NSNumber(value: value)) ?? "\(value)")
    }

    /// Breakdown-row format: at/above $100K use K with up to two
    /// decimals, trailing zeros trimmed ($202.5K, $101.25K, $150K);
    /// below $100K use full commas ($50,625, $15,000, $2,500).
    static func moneyRow(_ value: Int) -> String {
        let sign = value < 0 ? "-" : ""
        let v = abs(value)
        guard v >= 100_000 else { return sign + money(v) }
        var text = String(format: "%.2f", Double(v) / 1_000)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return "\(sign)$\(text)K"
    }

    /// Leaderboard rows: $31.4M / $812k
    static func moneyShort(_ value: Int) -> String {
        if value >= 1_000_000 {
            let m = Double(value) / 1_000_000
            return m >= 10 ? String(format: "$%.1fM", m) : String(format: "$%.2fM", m)
        }
        if value >= 1_000 { return "$\(value / 1_000)K" }
        return "$\(value)"
    }
}

/// Chamfered-corner HUD rectangle (cut corners, optional top notch
/// step like the reference result card).
struct ChamferedRect: Shape {
    var cut: CGFloat = 18
    var topNotch: Bool = false

    func path(in rect: CGRect) -> Path {
        let c = min(cut, min(rect.width, rect.height) / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + c, y: rect.minY))
        if topNotch {
            // Small stepped plateau in the top edge, left of centre.
            let n1 = rect.minX + rect.width * 0.30
            let n2 = rect.minX + rect.width * 0.52
            p.addLine(to: CGPoint(x: n1, y: rect.minY))
            p.addLine(to: CGPoint(x: n1 + 14, y: rect.minY - 7))
            p.addLine(to: CGPoint(x: n2, y: rect.minY - 7))
            p.addLine(to: CGPoint(x: n2 + 14, y: rect.minY))
        }
        p.addLine(to: CGPoint(x: rect.maxX - c, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + c))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - c))
        p.addLine(to: CGPoint(x: rect.maxX - c, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + c, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - c))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + c))
        p.closeSubpath()
        return p
    }
}

extension View {
    /// Navy HUD card: fill + cyan hairline.
    func cardSurface(radius: CGFloat = Theme.cardRadius) -> some View {
        background(RoundedRectangle(cornerRadius: radius).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(Theme.hairline, lineWidth: 1))
    }

    func raisedSurface(radius: CGFloat = Theme.controlRadius) -> some View {
        background(RoundedRectangle(cornerRadius: radius).fill(Theme.raised))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(Theme.hairline, lineWidth: 1))
    }

    /// Glowing gold chamfered HUD border (expanded result card).
    func hudSurface(cut: CGFloat = 18, topNotch: Bool = false) -> some View {
        background(ChamferedRect(cut: cut, topNotch: topNotch).fill(Theme.navyCard.opacity(0.97)))
            .overlay(ChamferedRect(cut: cut, topNotch: topNotch)
                .stroke(Theme.goldGradient, lineWidth: 2.5))
            .shadow(color: Theme.gold.opacity(0.40), radius: 10)
            .shadow(color: Theme.gold.opacity(0.18), radius: 24)
    }
}

/// Press feedback: scale down slightly.
struct PressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Theme.easeOut(0.15), value: configuration.isPressed)
    }
}
