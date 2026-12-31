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
                        .tracking(L10n.tracking(-0.5))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .fixedSize()
                    Text("Vault")
                        .font(Theme.display(16, .heavy))
                        .tracking(L10n.tracking(-0.5))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .fixedSize()
                }
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Grand Vault")
                        .font(Theme.display(24, .heavy))
                        .tracking(L10n.tracking(-0.5))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .fixedSize()
                    Text(tr("CAR SCANNER"))
                        .font(Theme.font(11, .bold))
                        .tracking(L10n.tracking(3))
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
        .accessibilityLabel(tr("Close"))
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
                .tracking(L10n.tracking(-0.5))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(Theme.display(19, .heavy))
                    .tracking(L10n.tracking(-0.5))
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
        Text(trf("+%@ Vice bonus", Theme.money(bonusUSD)))
            .font(Theme.font(13, .bold))
            .foregroundStyle(Theme.pink)
    }
}

/// Category in cyan.
struct CategoryLabel: View {
    let category: String
    var body: some View {
        Text(tr(category))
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
            row(icon: "car", label: tr("Base Value"),
                amount: Theme.moneyRow(vehicle.valueUSD), color: Theme.textPrimary)
            if let bonus = vehicle.worldFirstBonusUSD, bonus > 0 {
                row(icon: "trophy.fill", label: tr("World First"),
                    amount: "+" + Theme.moneyRow(bonus), color: Theme.gold)
            }
            if vehicle.viceBonusUSD > 0 {
                row(icon: "gamecontroller.fill", label: tr("Vice bonus"),
                    amount: "+" + Theme.moneyRow(vehicle.viceBonusUSD), color: Theme.pink)
            }
            if let bonus = vehicle.rarityBonusUSD, bonus > 0, let tier = vehicle.rarityTier {
                row(icon: "diamond.fill", label: trf("%@ Rarity", tr(tier)),
                    amount: "+" + Theme.moneyRow(bonus), color: Theme.goldPale)
            }
            if let bonus = vehicle.streakBonusUSD, bonus > 0 {
                row(icon: "flame.fill", label: tr("Streak bonus"),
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
                .tracking(L10n.tracking(-0.5))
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
                Text(trf("%@-DAY STREAK!", "\(days)"))
                    .font(Theme.display(20, .heavy))
                    .italic()
                    .tracking(L10n.tracking(-0.5))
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

    private var bodyColor: Color { found ? Theme.mint : Color(red:0.62,green:0.78,blue:0.92) }

    var body: some View {
        Canvas { context, size in
            // Ground shadow
            context.fill(Path(ellipseIn: CGRect(x:size.width*0.06,y:size.height*0.86,width:size.width*0.88,height:size.height*0.09)),
                         with:.color(.black.opacity(0.35)))
            switch category {
            case "Motorcycles": drawMotorcycle(context,size)
            case "Industrial": drawTractor(context,size)
            case "Other": drawPlane(context,size)
            case "Service": drawBoxTruck(context,size)
            default: drawCar(context,size)
            }
        }
    }

    private func pt(_ x:CGFloat,_ y:CGFloat,_ s:CGSize)->CGPoint{CGPoint(x:x*s.width,y:y*s.height)}
    private func smooth(_ pts:[(CGFloat,CGFloat)],_ s:CGSize)->Path{
        var path=Path(); guard pts.count>2 else {return path}
        let p=pts.map{pt($0.0,$0.1,s)}
        path.move(to:CGPoint(x:(p[0].x+p[1].x)/2,y:(p[0].y+p[1].y)/2))
        for i in 1..<p.count{
            let next=p[(i+1)%p.count]
            path.addQuadCurve(to:CGPoint(x:(p[i].x+next.x)/2,y:(p[i].y+next.y)/2),control:p[i])
        }
        path.closeSubpath(); return path
    }
    private func poly(_ pts:[(CGFloat,CGFloat)],_ s:CGSize)->Path{
        var path=Path(); path.move(to:pt(pts[0].0,pts[0].1,s))
        for q in pts.dropFirst(){path.addLine(to:pt(q.0,q.1,s))}; path.closeSubpath(); return path
    }
    private func wheel(_ c:GraphicsContext,_ s:CGSize,_ cx:CGFloat,_ r:CGFloat,_ cy:CGFloat=0.80){
        let R=r*s.height
        // arch cut
        c.fill(Path(ellipseIn:CGRect(x:cx*s.width-R*1.18,y:cy*s.height-R*1.18,width:R*2.36,height:R*2.36)),with:.color(Theme.raised))
        c.fill(Path(ellipseIn:CGRect(x:cx*s.width-R,y:cy*s.height-R,width:R*2,height:R*2)),with:.color(Color(red:0.03,green:0.05,blue:0.09)))
        c.stroke(Path(ellipseIn:CGRect(x:cx*s.width-R,y:cy*s.height-R,width:R*2,height:R*2)),with:.color(bodyColor.opacity(0.55)),lineWidth:max(1.5,s.height*0.018))
        let h=R*0.42
        c.fill(Path(ellipseIn:CGRect(x:cx*s.width-h,y:cy*s.height-h,width:h*2,height:h*2)),with:.color(Color(red:0.75,green:0.83,blue:0.90)))
        let hub=R*0.16
        c.fill(Path(ellipseIn:CGRect(x:cx*s.width-hub,y:cy*s.height-hub,width:hub*2,height:hub*2)),with:.color(Theme.bg))
    }
    private func windows(_ c:GraphicsContext,_ s:CGSize,_ shapes:[[(CGFloat,CGFloat)]]){
        for w in shapes{ c.fill(smooth(w,s),with:.color(Theme.bg.opacity(0.88))) }
    }
    private func detailLine(_ c:GraphicsContext,_ s:CGSize,_ a:(CGFloat,CGFloat),_ b:(CGFloat,CGFloat)){
        var p=Path(); p.move(to:pt(a.0,a.1,s)); p.addLine(to:pt(b.0,b.1,s))
        c.stroke(p,with:.color(Theme.bg.opacity(0.45)),lineWidth:max(1.2,s.height*0.014))
    }
    private func headlight(_ c:GraphicsContext,_ s:CGSize,_ x:CGFloat=0.945,_ y:CGFloat=0.60){
        c.fill(Path(ellipseIn:CGRect(x:x*s.width-3,y:y*s.height-3,width:7,height:6)),with:.color(Theme.gold))
    }

    private func drawCar(_ c:GraphicsContext,_ s:CGSize){
        let outline:[(CGFloat,CGFloat)]; let glass:[[(CGFloat,CGFloat)]]; var wr:CGFloat=0.115; var wy:CGFloat=0.80
        switch category{
        case "Super":
            outline=[(0.03,0.74),(0.05,0.63),(0.16,0.57),(0.30,0.50),(0.40,0.34),(0.54,0.29),(0.68,0.36),(0.84,0.47),(0.95,0.55),(0.97,0.64),(0.97,0.78),(0.88,0.81),(0.12,0.81),(0.04,0.79)]
            glass=[[(0.42,0.48),(0.47,0.36),(0.55,0.33),(0.65,0.40),(0.72,0.48)]]
        case "Sports":
            outline=[(0.03,0.75),(0.06,0.61),(0.20,0.54),(0.34,0.42),(0.44,0.31),(0.58,0.29),(0.70,0.38),(0.82,0.48),(0.94,0.56),(0.97,0.65),(0.97,0.79),(0.12,0.81),(0.04,0.79)]
            glass=[[(0.40,0.50),(0.47,0.35),(0.57,0.33),(0.66,0.41),(0.73,0.50)]]
        case "Coupes":
            outline=[(0.03,0.76),(0.05,0.60),(0.16,0.54),(0.30,0.44),(0.42,0.30),(0.58,0.28),(0.74,0.40),(0.90,0.52),(0.96,0.60),(0.96,0.79),(0.12,0.81),(0.04,0.79)]
            glass=[[(0.38,0.51),(0.45,0.34),(0.57,0.32),(0.69,0.42),(0.76,0.51)]]
        case "Muscle":
            outline=[(0.03,0.76),(0.04,0.56),(0.10,0.52),(0.30,0.50),(0.38,0.33),(0.46,0.29),(0.62,0.29),(0.70,0.46),(0.88,0.50),(0.97,0.56),(0.97,0.79),(0.12,0.81),(0.04,0.79)]
            glass=[[(0.41,0.48),(0.45,0.34),(0.60,0.33),(0.66,0.48)]]
        case "Sedans":
            outline=[(0.03,0.76),(0.05,0.60),(0.16,0.55),(0.28,0.52),(0.38,0.33),(0.46,0.29),(0.64,0.29),(0.74,0.48),(0.90,0.53),(0.96,0.60),(0.96,0.79),(0.12,0.81),(0.04,0.79)]
            glass=[[(0.40,0.50),(0.45,0.34),(0.53,0.33),(0.53,0.50)],[(0.56,0.50),(0.56,0.33),(0.63,0.34),(0.70,0.50)]]
        case "Compacts":
            outline=[(0.06,0.76),(0.08,0.58),(0.20,0.53),(0.30,0.50),(0.40,0.31),(0.50,0.27),(0.70,0.29),(0.82,0.42),(0.92,0.54),(0.95,0.66),(0.94,0.79),(0.14,0.81),(0.07,0.79)]
            glass=[[(0.42,0.49),(0.47,0.33),(0.56,0.32),(0.56,0.49)],[(0.59,0.49),(0.59,0.32),(0.69,0.34),(0.78,0.49)]]
            wr=0.105
        case "SUVs":
            outline=[(0.04,0.77),(0.05,0.50),(0.10,0.44),(0.20,0.26),(0.28,0.21),(0.74,0.21),(0.84,0.27),(0.93,0.42),(0.96,0.52),(0.96,0.79),(0.12,0.81),(0.05,0.79)]
            glass=[[(0.24,0.42),(0.30,0.26),(0.44,0.25),(0.44,0.42)],[(0.47,0.42),(0.47,0.25),(0.62,0.25),(0.62,0.42)],[(0.65,0.42),(0.65,0.25),(0.74,0.27),(0.82,0.42)]]
            wr=0.12
        case "Off-Road":
            outline=[(0.04,0.75),(0.04,0.34),(0.08,0.29),(0.62,0.29),(0.68,0.31),(0.72,0.46),(0.90,0.48),(0.96,0.54),(0.96,0.77),(0.12,0.80),(0.05,0.78)]
            glass=[[(0.10,0.45),(0.11,0.33),(0.30,0.33),(0.30,0.45)],[(0.33,0.45),(0.33,0.33),(0.52,0.33),(0.52,0.45)],[(0.55,0.45),(0.55,0.33),(0.63,0.34),(0.67,0.45)]]
            wr=0.13; wy=0.79
        case "Emergency":
            outline=[(0.04,0.77),(0.05,0.50),(0.10,0.44),(0.20,0.26),(0.28,0.21),(0.74,0.21),(0.84,0.27),(0.93,0.42),(0.96,0.52),(0.96,0.79),(0.12,0.81),(0.05,0.79)]
            glass=[[(0.24,0.42),(0.30,0.26),(0.48,0.25),(0.48,0.42)],[(0.51,0.42),(0.51,0.25),(0.68,0.26),(0.80,0.42)]]
            wr=0.12
        case "Vans":
            outline=[(0.05,0.77),(0.05,0.32),(0.09,0.25),(0.58,0.23),(0.76,0.31),(0.91,0.50),(0.95,0.60),(0.95,0.79),(0.13,0.81),(0.06,0.79)]
            glass=[[(0.12,0.42),(0.13,0.29),(0.34,0.28),(0.34,0.42)],[(0.37,0.42),(0.37,0.28),(0.56,0.27),(0.56,0.42)],[(0.62,0.42),(0.66,0.30),(0.76,0.36),(0.85,0.48),(0.68,0.47)]]
            wr=0.11
        case "Utility":
            outline=[(0.03,0.76),(0.04,0.50),(0.50,0.50),(0.54,0.30),(0.60,0.26),(0.76,0.26),(0.84,0.44),(0.95,0.50),(0.97,0.60),(0.97,0.79),(0.12,0.81),(0.04,0.79)]
            glass=[[(0.57,0.46),(0.59,0.31),(0.68,0.30),(0.68,0.46)],[(0.71,0.46),(0.71,0.30),(0.76,0.31),(0.81,0.46)]]
            wr=0.12
        default:
            outline=[(0.03,0.76),(0.05,0.60),(0.16,0.54),(0.30,0.44),(0.42,0.30),(0.58,0.28),(0.74,0.40),(0.90,0.52),(0.96,0.60),(0.96,0.79),(0.12,0.81),(0.04,0.79)]
            glass=[[(0.38,0.51),(0.45,0.34),(0.57,0.32),(0.69,0.42),(0.76,0.51)]]
        }
        c.fill(smooth(outline,s),with:.color(bodyColor))
        windows(c,s,glass)
        // Door shut line + handle
        detailLine(c,s,(0.55,0.50),(0.55,0.76))
        detailLine(c,s,(0.48,0.55),(0.53,0.55))
        if category=="Utility"{ detailLine(c,s,(0.06,0.56),(0.48,0.56)) }
        if category=="Off-Road"{
            detailLine(c,s,(0.12,0.24),(0.60,0.24)) // roof rail
            c.fill(Path(ellipseIn:CGRect(x:0.005*s.width,y:0.42*s.height,width:0.045*s.width,height:0.24*s.height)),with:.color(Theme.bg.opacity(0.8))) // spare
        }
        if category=="Emergency"{
            c.fill(Path(roundedRect:CGRect(x:0.36*s.width,y:0.13*s.height,width:0.30*s.width,height:0.055*s.height),cornerRadius:4),with:.color(Theme.pink))
            c.fill(Path(roundedRect:CGRect(x:0.36*s.width,y:0.13*s.height,width:0.15*s.width,height:0.055*s.height),cornerRadius:4),with:.color(Theme.cyan))
        }
        headlight(c,s,0.945, category=="SUVs"||category=="Vans" ? 0.55 : 0.62)
        wheel(c,s,0.24,wr,wy); wheel(c,s,0.76,wr,wy)
    }

    private func drawBoxTruck(_ c:GraphicsContext,_ s:CGSize){
        // Cargo box
        c.fill(Path(roundedRect:CGRect(x:0.03*s.width,y:0.16*s.height,width:0.55*s.width,height:0.62*s.height),cornerRadius:6),with:.color(bodyColor))
        detailLine(c,s,(0.07,0.24),(0.54,0.24)); detailLine(c,s,(0.07,0.70),(0.54,0.70))
        // Cab
        c.fill(smooth([(0.58,0.78),(0.59,0.30),(0.63,0.25),(0.78,0.25),(0.86,0.42),(0.95,0.52),(0.97,0.62),(0.96,0.79),(0.60,0.80)],s),with:.color(bodyColor))
        windows(c,s,[[(0.63,0.48),(0.64,0.31),(0.76,0.31),(0.83,0.48)]])
        detailLine(c,s,(0.62,0.54),(0.62,0.76))
        headlight(c,s,0.945,0.63)
        wheel(c,s,0.20,0.105); wheel(c,s,0.42,0.105); wheel(c,s,0.80,0.11)
    }
    private func drawMotorcycle(_ c:GraphicsContext,_ s:CGSize){
        wheel(c,s,0.20,0.17,0.72); wheel(c,s,0.80,0.17,0.72)
        var frame=Path()
        frame.move(to:pt(0.20,0.72,s)); frame.addLine(to:pt(0.42,0.48,s)); frame.addLine(to:pt(0.62,0.46,s)); frame.addLine(to:pt(0.80,0.72,s))
        frame.move(to:pt(0.42,0.48,s)); frame.addLine(to:pt(0.50,0.70,s)); frame.addLine(to:pt(0.68,0.68,s))
        c.stroke(frame,with:.color(bodyColor),style:StrokeStyle(lineWidth:max(4,s.height*0.055),lineCap:.round,lineJoin:.round))
        c.fill(smooth([(0.34,0.46),(0.44,0.36),(0.60,0.36),(0.66,0.44),(0.52,0.50),(0.38,0.50)],s),with:.color(bodyColor)) // tank
        detailLine(c,s,(0.24,0.40),(0.40,0.42)) // seat
        var fork=Path(); fork.move(to:pt(0.80,0.72,s)); fork.addLine(to:pt(0.68,0.30,s)); fork.addLine(to:pt(0.62,0.26,s))
        c.stroke(fork,with:.color(bodyColor),style:StrokeStyle(lineWidth:max(3,s.height*0.04),lineCap:.round,lineJoin:.round))
    }
    private func drawTractor(_ c:GraphicsContext,_ s:CGSize){
        c.fill(smooth([(0.34,0.78),(0.36,0.34),(0.42,0.26),(0.62,0.26),(0.68,0.34),(0.68,0.58),(0.92,0.58),(0.96,0.66),(0.95,0.79),(0.40,0.80)],s),with:.color(bodyColor))
        windows(c,s,[[(0.41,0.52),(0.43,0.32),(0.61,0.32),(0.63,0.52)]])
        detailLine(c,s,(0.72,0.30),(0.72,0.56)) // exhaust
        wheel(c,s,0.34,0.20,0.72); wheel(c,s,0.82,0.115,0.80)
    }
    private func drawPlane(_ c:GraphicsContext,_ s:CGSize){
        c.fill(smooth([(0.04,0.58),(0.20,0.46),(0.55,0.42),(0.88,0.46),(0.97,0.54),(0.88,0.64),(0.40,0.68),(0.14,0.66)],s),with:.color(bodyColor))
        c.fill(poly([(0.42,0.62),(0.58,0.62),(0.72,0.88),(0.58,0.88)],s),with:.color(bodyColor)) // wing
        c.fill(poly([(0.06,0.52),(0.16,0.24),(0.24,0.24),(0.24,0.50)],s),with:.color(bodyColor)) // tail
        windows(c,s,[[(0.62,0.50),(0.68,0.45),(0.80,0.47),(0.84,0.52)]])
        detailLine(c,s,(0.96,0.34),(0.96,0.74)) // prop
        wheel(c,s,0.55,0.055,0.86); wheel(c,s,0.78,0.055,0.86)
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

