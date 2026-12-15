import SwiftUI

// MARK: - Logo

/// Flat mark: dark tile, hairline border, amber parking-bay brackets.
/// Wordmark in medium sentence case, no gradient text.
struct LogoView: View {
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            LogoTile(size: compact ? 36 : 44)
            VStack(alignment: .leading, spacing: 2) {
                Text("Grand Vault")
                    .font(Theme.font(compact ? 16 : 18, .medium))
                    .foregroundStyle(Theme.textPrimary)
                Text("Street scanner")
                    .font(Theme.font(compact ? 12 : 13))
                    .foregroundStyle(Theme.textMuted)
            }
        }
    }
}

struct LogoTile: View {
    var size: CGFloat = 44
    var body: some View {
        RoundedRectangle(cornerRadius: 12)
            .fill(Theme.card)
            .frame(width: size, height: size)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.hairline, lineWidth: 1))
            .overlay {
                ScanBracketIcon(color: Theme.accent, lineWidth: max(2, size * 0.055))
                    .frame(width: size * 0.56, height: size * 0.56)
            }
    }
}

/// Four L-shaped parking-bay corner brackets around a centre dot.
/// The signature detail: scanner viewport and logo glyph only.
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
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Theme.card))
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
                .font(Theme.font(22, .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(Theme.mono(16, .medium))
                    .foregroundStyle(Theme.textPrimary)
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
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: diameter, height: diameter)
                .background(Circle().fill(Theme.card))
                .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(PressButtonStyle())
    }
}

// MARK: - Buttons

/// Primary: off-white fill, dark text. Secondary: raised surface, hairline.
/// Radius 12 — not everything is a pill.
struct PrimaryButton: View {
    let title: String
    var systemName: String?
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemName {
                    Image(systemName: systemName)
                        .font(.system(size: 17, weight: .regular))
                }
                Text(title).font(Theme.font(16, .medium))
            }
            .foregroundStyle(Theme.onPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(RoundedRectangle(cornerRadius: Theme.controlRadius)
                .fill(Theme.textPrimary))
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
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                }
                Text(title).font(Theme.font(16, .medium))
            }
            .foregroundStyle(Theme.textPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .raisedSurface()
        }
        .buttonStyle(PressButtonStyle())
    }
}

/// Filter selection is a surface step, not a coloured fill.
struct FilterButton: View {
    let title: String
    let selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.font(15, selected ? .medium : .regular))
                .foregroundStyle(selected ? Theme.textPrimary : Theme.textSecondary)
                .padding(.horizontal, 16)
                .frame(height: 40)
                .background(RoundedRectangle(cornerRadius: Theme.controlRadius)
                    .fill(selected ? Theme.raised : Theme.card))
                .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                    .stroke(Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(PressButtonStyle())
    }
}

/// Bonus is quiet amber mono text, no pill, no gradient.
struct ViceBonusText: View {
    let bonusUSD: Int
    var body: some View {
        Text("+\(Theme.money(bonusUSD)) Vice bonus")
            .font(Theme.mono(13))
            .foregroundStyle(Theme.accent)
    }
}

/// Category is quiet text. Sentence case, no tracked uppercase tag.
struct CategoryLabel: View {
    let category: String
    var body: some View {
        Text(category)
            .font(Theme.font(13))
            .foregroundStyle(Theme.textSecondary)
    }
}

// MARK: - Viewport brackets

/// Parking-bay corner brackets. Off-white while framing; they turn
/// amber on lock. `inset` tightens them while the button is held.
struct CornerBrackets: View {
    var inset: CGFloat = 16
    var arm: CGFloat = 32
    var locked: Bool = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let color = locked ? Theme.accent : Theme.textPrimary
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
/// Locked Vice entries render it muted grey; found entries in primary
/// text colour on the raised surface. No gradient fill.
struct VehicleSilhouette: View {
    let category: String
    var found: Bool = false

    var body: some View {
        Canvas { context, size in
            let path = Self.path(category: category, in: size)
            context.fill(path, with: .color(found ? Theme.textPrimary : Theme.textMuted))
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
        Group {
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
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(copied ? Theme.success : Theme.textSecondary)
                        .frame(width: 44, height: 44)
                        .raisedSurface()
                }
                .buttonStyle(PressButtonStyle())
                .accessibilityLabel("Copy referral link")
                ShareLink(item: link) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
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
