import SwiftUI

// MARK: - Logo

/// Our mark: navy tile with a cyan-to-pink gradient edge and the
/// parking-bracket glyph in mint. Wordmark heavy white over a
/// tracked cyan subtitle.
struct LogoView: View {
    var compact: Bool = false

    var body: some View {
        HStack(spacing: compact ? 8 : 10) {
            LogoTile(size: compact ? 36 : 52)
            if compact {
                // Stacked wordmark: single-line "Grand Vault" plus the
                // alias pill and round buttons overflowed 375–390pt
                // and squeezed the alias to "..." on device.
                VStack(alignment: .leading, spacing: 0) {
                    Text("Grand")
                        .font(Theme.display(16, .heavy))
                        .tracking(-0.5)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .fixedSize()
                    Text("Vault")
                        .font(Theme.display(16, .heavy))
                        .tracking(-0.5)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .fixedSize()
                }
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Grand Vault")
                        .font(Theme.display(24, .heavy))
                        .tracking(-0.5)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .fixedSize()
                    Text("STREET SCANNER")
                        .font(Theme.font(11, .bold))
                        .tracking(3)
                        .foregroundStyle(Theme.cyan)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
        }
    }
}

struct LogoTile: View {
    var size: CGFloat = 52
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28)
            .fill(LinearGradient(colors: [Theme.raised, Theme.navyCard],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size, height: size)
            .overlay(RoundedRectangle(cornerRadius: size * 0.28)
                .stroke(LinearGradient(colors: [Theme.cyan, Theme.pink],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 2))
            .overlay {
                ScanBracketIcon(color: Theme.mint, lineWidth: max(2, size * 0.06))
                    .frame(width: size * 0.58, height: size * 0.58)
            }
    }
}

/// Four L-shaped parking-bay corner brackets around a centre dot.
/// The signature detail: scanner framing brackets and logo glyph.
struct ScanBracketIcon: View {
    var color: Color = Theme.textPrimary
    var lineWidth: CGFloat = 2.5

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let arm = w * 0.34
            let corners: [(CGPoint, CGPoint, CGPoint)] = [
                (CGPoint(x: 0, y: arm), CGPoint(x: 0, y: 0), CGPoint(x: arm, y: 0)),
                (CGPoint(x: w - arm, y: 0), CGPoint(x: w, y: 0), CGPoint(x: w, y: arm)),
                (CGPoint(x: w, y: h - arm), CGPoint(x: w, y: h), CGPoint(x: w - arm, y: h)),
                (CGPoint(x: arm, y: h), CGPoint(x: 0, y: h), CGPoint(x: 0, y: h - arm))
            ]
            for (a, b, c) in corners {
                var path = Path()
                path.move(to: a); path.addLine(to: b); path.addLine(to: c)
                context.stroke(path, with: .color(color),
                               style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            }
            let r = w * 0.07
            context.fill(Path(ellipseIn: CGRect(x: w / 2 - r, y: h / 2 - r, width: r * 2, height: r * 2)),
                         with: .color(color))
        }
    }
}

// MARK: - Sheet chrome

struct CloseButton: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.raised))
                .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityLabel("Close")
    }
}

struct SheetHeader: View {
    let title: String
    var trailing: String?
    var onClose: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(title)
                .font(Theme.display(24, .heavy))
                .tracking(-0.5)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(Theme.display(19, .heavy))
                    .tracking(-0.5)
                    .foregroundStyle(Theme.mint)
            }
            CloseButton(action: onClose)
        }
        .padding(.horizontal, Theme.pagePadding)
        .padding(.top, 20)
        .padding(.bottom, 16)
    }
}

struct IconCircleButton: View {
    let systemName: String
    var diameter: CGFloat = 40
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: diameter, height: diameter)
                .background(Circle().fill(Theme.pillBg))
                .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(PressButtonStyle())
    }
}

// MARK: - Buttons

/// Primary: mint fill, dark text, soft mint glow. Secondary: navy
/// raised surface with a cyan hairline.
struct PrimaryButton: View {
    let title: String
    var systemName: String?
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemName {
                    Image(systemName: systemName)
                        .font(.system(size: 17, weight: .bold))
                }
                Text(title).font(Theme.font(17, .bold))
            }
            .foregroundStyle(Theme.onPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(RoundedRectangle(cornerRadius: Theme.controlRadius)
                .fill(Theme.mint))
            .shadow(color: Theme.mint.opacity(0.22), radius: 8)
        }
        .buttonStyle(PressButtonStyle())
    }
}

struct SecondaryButton: View {
    let title: String
    var systemName: String?
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemName {
                    Image(systemName: systemName)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.cyan)
                }
                Text(title).font(Theme.font(16, .bold))
            }
            .foregroundStyle(Theme.textPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .raisedSurface()
        }
        .buttonStyle(PressButtonStyle())
    }
}

/// Filter: selected is a mint pill with dark text.
struct FilterButton: View {
    let title: String
    let selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.font(15, .bold))
                .foregroundStyle(selected ? Theme.onPrimary : Theme.textSecondary)
                .padding(.horizontal, 16)
                .frame(height: 40)
                .background(Capsule().fill(selected ? Theme.mint : Theme.card))
                .overlay(Capsule().stroke(selected ? Color.clear : Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(PressButtonStyle())
    }
}

/// Vice bonus in pink, matching the result-card row.
struct ViceBonusText: View {
    let bonusUSD: Int
    var body: some View {
        Text("+\(Theme.money(bonusUSD)) Vice bonus")
            .font(Theme.font(13, .bold))
            .foregroundStyle(Theme.pink)
    }
}

/// Category in cyan.
struct CategoryLabel: View {
    let category: String
    var body: some View {
        Text(category)
            .font(Theme.font(13, .bold))
            .foregroundStyle(Theme.cyan)
    }
}

// MARK: - Score breakdown rows + streak banner

/// Breakdown rows in fixed order: Base Value, World First,
/// Vice bonus, Rarity, Streak bonus. Only earned rows show.
/// Amounts use the abbreviated row format; the headline total
/// elsewhere always shows full commas.
struct BreakdownRows: View {
    let vehicle: ScannedVehicle
    var compact: Bool = false

    var body: some View {
        VStack(spacing: compact ? 8 : 12) {
            row(icon: "car", label: "Base Value",
                amount: Theme.moneyRow(vehicle.valueUSD), color: Theme.textPrimary)
            if let bonus = vehicle.worldFirstBonusUSD, bonus > 0 {
                row(icon: "trophy.fill", label: "World First",
                    amount: "+" + Theme.moneyRow(bonus), color: Theme.gold)
            }
            if vehicle.viceBonusUSD > 0 {
                row(icon: "gamecontroller.fill", label: "Vice bonus",
                    amount: "+" + Theme.moneyRow(vehicle.viceBonusUSD), color: Theme.pink)
            }
            if let bonus = vehicle.rarityBonusUSD, bonus > 0, let tier = vehicle.rarityTier {
                row(icon: "diamond.fill", label: "\(tier) Rarity",
                    amount: "+" + Theme.moneyRow(bonus), color: Theme.goldPale)
            }
            if let bonus = vehicle.streakBonusUSD, bonus > 0 {
                row(icon: "flame.fill", label: "Streak bonus",
                    amount: "+" + Theme.moneyRow(bonus), color: Theme.flame)
            }
        }
    }

    private func row(icon: String, label: String, amount: String, color: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: compact ? 15 : 17, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 24)
            Text(label)
                .font(Theme.font(compact ? 15 : 16, .bold))
                .foregroundStyle(color)
            Spacer()
            Text(amount)
                .font(Theme.display(compact ? 16 : 18, .heavy))
                .tracking(-0.5)
                .foregroundStyle(color)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}

/// Brown/amber streak banner: big flame, "N-DAY STREAK!", next
/// milestone ("2 more days to +2%" / "Max streak bonus +10%").
struct StreakBanner: View {
    let days: Int

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "flame.fill")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(LinearGradient(
                    colors: [Theme.gold, Theme.flame],
                    startPoint: .top, endPoint: .bottom))
                .shadow(color: Theme.flame.opacity(0.35), radius: 6)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(days)-DAY STREAK!")
                    .font(Theme.display(20, .heavy))
                    .italic()
                    .tracking(-0.5)
                    .foregroundStyle(Theme.textPrimary)
                Text(ScoreEngine.streakBannerSubtitle(days: days))
                    .font(Theme.font(15, .bold))
                    .foregroundStyle(Theme.gold)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 14)
            .fill(LinearGradient(colors: [Theme.streakBrown,
                                          Color(red: 0.078, green: 0.043, blue: 0.024)],
                                 startPoint: .leading, endPoint: .trailing)))
        .overlay(RoundedRectangle(cornerRadius: 14)
            .stroke(Theme.flame.opacity(0.45), lineWidth: 1))
    }
}

// MARK: - Viewport brackets

/// Parking-bay corner brackets. Cyan while framing; mint on lock. `inset` tightens them while the button is held.
struct CornerBrackets: View {
    var inset: CGFloat = 16
    var arm: CGFloat = 32
    var locked: Bool = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let color = locked ? Theme.mint : Theme.cyan
            bracket(x: inset, y: inset, flipX: false, flipY: false, color: color)
            bracket(x: w - inset - arm, y: inset, flipX: true, flipY: false, color: color)
            bracket(x: inset, y: h - inset - arm, flipX: false, flipY: true, color: color)
            bracket(x: w - inset - arm, y: h - inset - arm, flipX: true, flipY: true, color: color)
        }
        .allowsHitTesting(false)
        .animation(Theme.easeOut(0.2), value: locked)
    }

    private func bracket(x: CGFloat, y: CGFloat, flipX: Bool, flipY: Bool, color: Color) -> some View {
        Path { path in
            path.move(to: CGPoint(x: 0, y: arm))
            path.addLine(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: arm, y: 0))
        }
        .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        .frame(width: arm, height: arm)
        .scaleEffect(x: flipX ? -1 : 1, y: flipY ? -1 : 1)
        .offset(x: x, y: y)
    }
}

// MARK: - Vehicle silhouettes (Vice catalog / fallbacks)

/// Flat side-profile silhouette per category, drawn as a filled path.
/// Locked Vice entries render it muted; found entries in mint
/// on the raised surface.
struct VehicleSilhouette: View {
    let category: String
    var found: Bool = false

    var body: some View {
        Canvas { context, size in
            let path = Self.path(category: category, in: size)
            context.fill(path, with: .color(found ? Theme.mint : Theme.textMuted))
            // Wheels cut out in the surface colour behind the silhouette.
            for cx in Self.wheelCenters(category: category) {
                let r = size.height * 0.11
                let rect = CGRect(x: size.width * cx - r, y: size.height * 0.80 - r,
                                  width: r * 2, height: r * 2)
                context.fill(Path(ellipseIn: rect), with: .color(Theme.raised))
                let hub = rect.insetBy(dx: r * 0.55, dy: r * 0.55)
                context.fill(Path(ellipseIn: hub),
                             with: .color(found ? Theme.textMuted : Theme.textSecondary))
            }
        }
    }

    static func wheelCenters(category: String) -> [CGFloat] {
        switch category {
        case "Motorcycles": return [0.22, 0.78]
        case "Other": return []
        default: return [0.24, 0.76]
        }
    }

    /// Normalised body outlines (x, y in 0...1, y down). Original shapes.
    static func outline(category: String) -> [(CGFloat, CGFloat)] {
        switch category {
        case "SUVs", "Off-Road", "Emergency":
            return [(0.04,0.78),(0.05,0.55),(0.10,0.50),(0.18,0.30),(0.26,0.24),(0.72,0.24),
                    (0.82,0.28),(0.94,0.42),(0.96,0.55),(0.96,0.78),(0.86,0.80),(0.66,0.80),
                    (0.34,0.80),(0.14,0.80)]
        case "Vans", "Service":
            return [(0.05,0.78),(0.05,0.30),(0.10,0.24),(0.62,0.24),(0.80,0.34),(0.94,0.52),
                    (0.95,0.78),(0.86,0.80),(0.66,0.80),(0.34,0.80),(0.14,0.80)]
        case "Utility":
            return [(0.04,0.78),(0.05,0.52),(0.16,0.48),(0.24,0.28),(0.30,0.24),(0.52,0.24),
                    (0.58,0.48),(0.94,0.48),(0.96,0.55),(0.96,0.78),(0.86,0.80),(0.66,0.80),
                    (0.34,0.80),(0.14,0.80)]
        case "Motorcycles":
            return [(0.10,0.72),(0.20,0.52),(0.34,0.46),(0.44,0.34),(0.58,0.36),(0.68,0.28),
                    (0.78,0.30),(0.86,0.55),(0.90,0.72),(0.80,0.76),(0.60,0.70),(0.40,0.70),
                    (0.22,0.76)]
        case "Super", "Sports":
            return [(0.03,0.76),(0.06,0.60),(0.20,0.52),(0.38,0.34),(0.55,0.30),(0.72,0.38),
                    (0.90,0.48),(0.97,0.58),(0.97,0.76),(0.86,0.79),(0.66,0.79),(0.34,0.79),
                    (0.14,0.79)]
        case "Industrial":
            return [(0.08,0.78),(0.08,0.45),(0.20,0.42),(0.26,0.20),(0.48,0.20),(0.54,0.42),
                    (0.78,0.42),(0.90,0.55),(0.92,0.78),(0.84,0.80),(0.64,0.80),(0.34,0.80),
                    (0.16,0.80)]
        case "Other":
            return [(0.06,0.62),(0.30,0.52),(0.44,0.34),(0.58,0.34),(0.66,0.50),(0.92,0.44),
                    (0.96,0.52),(0.80,0.62),(0.62,0.66),(0.40,0.70),(0.16,0.70)]
        default: // Coupes, Muscle, Sedans, Compacts
            return [(0.04,0.77),(0.06,0.58),(0.16,0.52),(0.30,0.32),(0.42,0.27),(0.62,0.27),
                    (0.76,0.42),(0.92,0.50),(0.96,0.60),(0.96,0.77),(0.86,0.80),(0.66,0.80),
                    (0.34,0.80),(0.14,0.80)]
        }
    }

    static func path(category: String, in size: CGSize) -> Path {
        let outlinePoints = outline(category: category)
        var path = Path()
        guard let first = outlinePoints.first else { return path }
        path.move(to: CGPoint(x: first.0 * size.width, y: first.1 * size.height))
        for pt in outlinePoints.dropFirst() {
            path.addLine(to: CGPoint(x: pt.0 * size.width, y: pt.1 * size.height))
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Vehicle photo

struct VehiclePhotoView: View {
    @EnvironmentObject var store: AppStore
    let vehicle: ScannedVehicle
    var cornerRadius: CGFloat = 12

    var body: some View {
        // Bounded-overlay pattern: Color.clear takes exactly the
        // frame the parent gives this view, and the photo rides in
        // its overlay (overlays never affect layout). A bare
        // resizable scaledToFill image instead reports its own
        // aspect-derived size, overflowing the card, covering the
        // text below it and bleeding into the next grid row.
        Color.clear
            .overlay {
                if let image = store.photo(for: vehicle) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        Theme.raised
                        VehicleSilhouette(category: vehicle.category, found: vehicle.isVice)
                            .padding(16)
                    }
                }
            }
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}

// MARK: - Referral expand

struct ReferralExpandView: View {
    let link: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Refer a friend and you both get $1,000 added to your garage when they scan their first vehicle.")
                .font(Theme.font(14))
                .foregroundStyle(Theme.textSecondary)
            HStack(spacing: 8) {
                Text(link)
                    .font(Theme.mono(13))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.bg))
                    .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                        .stroke(Theme.hairline, lineWidth: 1))
                Button {
                    UIPasteboard.general.string = link
                    copied = true
                    Haptics.tick()
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(copied ? Theme.mint : Theme.cyan)
                        .frame(width: 44, height: 44)
                        .raisedSurface()
                }
                .buttonStyle(PressButtonStyle())
                .accessibilityLabel("Copy referral link")
                ShareLink(item: link) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.cyan)
                        .frame(width: 44, height: 44)
                        .raisedSurface()
                }
                .accessibilityLabel("Share referral link")
            }
            if copied {
                Text("Link copied")
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.success)
            }
        }
    }
}
