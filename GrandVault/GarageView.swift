import SwiftUI

/// Garage sheet: header + total, collection progress,
/// All / Vice Vehicles filters. All = your scanned vehicles with
/// their real scan photos (honestly empty before the first scan).
/// Vice Vehicles = the 176-entry catalog, locked until found.
struct GarageSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    /// True when shown as the Garage tab (no close button, banner slot).
    var embedded: Bool = false
    /// Lets the empty-state CTA jump straight to the scanner.
    var selectedTab: Binding<AppTab>?
    @State private var filter: Filter = .all
    @State private var selectedVehicle: ScannedVehicle?
    @State private var previewVice: ViceVehicle?
    @State private var jumpCategory: String?

    enum Filter { case all, vice }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                if embedded {
                    HStack(alignment: .firstTextBaseline) {
                        Text(tr("Garage"))
                            .font(Theme.display(28, .heavy))
                            .tracking(L10n.tracking(-0.5))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Text(Theme.money(store.displayedTotalUSD))
                            .font(Theme.display(19, .heavy))
                            .foregroundStyle(Theme.mint)
                    }
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.top, 16)
                    .padding(.bottom, 12)
                } else {
                    SheetHeader(title: tr("Garage"),
                                trailing: Theme.money(store.displayedTotalUSD)) { dismiss() }
                }
                HStack(spacing: 12) {
                    FilterButton(title: tr("All"), selected: filter == .all) { filter = .all }
                    FilterButton(title: tr("Vice Vehicles"), selected: filter == .vice) { filter = .vice }
                    Spacer()
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.bottom, 12)

                if store.bountyCreditUSD > 0 {
                    HStack(spacing: 8) {
                        Image(systemName: "target")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.gold)
                        Text(tr("Bounty credit"))
                            .font(Theme.font(14, .bold))
                            .foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Text("+" + Theme.money(store.bountyCreditUSD))
                            .font(Theme.display(16, .heavy))
                            .foregroundStyle(Theme.gold)
                        Text(tr("included in total"))
                            .font(Theme.font(12, .bold))
                            .foregroundStyle(Theme.textMuted)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                        .stroke(Theme.gold.opacity(0.45), lineWidth: 1))
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.bottom, 14)
                }

                if filter == .all {
                    allGrid
                } else {
                    viceCatalog
                }
                if embedded {
                    AdBannerSlot()
                }
            }
        }
        .sheet(item: $selectedVehicle) { vehicle in
            VehicleDetailSheet(vehicle: vehicle, isOwn: true)
                .environmentObject(store)
                .presentationDragIndicator(.hidden)
        }
        .overlay {
            if let vice = previewVice {
                VicePreviewOverlay(vice: vice,
                                   foundVehicle: store.displayedGarage.first { $0.viceID == vice.id }) {
                    previewVice = nil
                }
            }
        }
    }

    // MARK: All

    private var allGrid: some View {
        Group {
            if store.displayedGarage.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Image(systemName: "door.garage.closed")
                            .font(.system(size: 36, weight: .bold))
                            .foregroundStyle(Theme.mint)
                        Text(tr("Your garage is empty"))
                            .font(Theme.display(24, .heavy))
                            .tracking(L10n.tracking(-0.5))
                            .foregroundStyle(Theme.textPrimary)
                        Text(tr("Scan a real car with your camera and it lands here with its photo, value and rarity. No account needed."))
                            .font(Theme.font(15))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        FirstScanTips()
                        PrimaryButton(title: tr("Start scanning")) { goScan() }
                        CouchChallengeCard()
                    }
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.top, 12)
                    .padding(.bottom, Theme.tabClearance + 16)
                }
            } else {
                ScrollView {
                    CouchChallengeCard()
                        .padding(.horizontal, Theme.pagePadding)
                        .padding(.bottom, 16)
                    CollectionProgressCard()
                        .padding(.horizontal, Theme.pagePadding)
                        .padding(.bottom, 16)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 16),
                                        GridItem(.flexible(), spacing: 16)], spacing: 20) {
                        ForEach(store.displayedGarage) { vehicle in
                            Button { selectedVehicle = vehicle } label: {
                                GarageCard(vehicle: vehicle)
                            }
                            .buttonStyle(PressButtonStyle())
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, Theme.tabClearance + 16)
                }
            }
        }
    }

    private func goScan() {
        if let selectedTab {
            selectedTab.wrappedValue = .scanner
        } else if !embedded {
            dismiss()
        }
    }

    // MARK: Vice catalog

    private var viceCatalog: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Vice Vehicles"))
                        .font(Theme.display(19, .heavy))
                        .foregroundStyle(Theme.textPrimary)
                    Text(trf("%@/%@ found", "\(store.foundViceIDs.count)", "\(ViceCatalog.all.count)"))
                        .font(Theme.font(13, .bold))
                        .foregroundStyle(Theme.pink)
                }
                Spacer()
                Menu {
                    ForEach(ViceCatalog.categories, id: \.name) { category in
                        Button(trf("%@ (%@)", tr(category.name), "\(category.count)")) {
                            jumpCategory = category.name
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text(tr("Category"))
                            .font(Theme.font(14, .bold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 16)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                        .stroke(Theme.hairline, lineWidth: 1))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            ProgressBar(fraction: Double(store.foundViceIDs.count)
                        / Double(max(ViceCatalog.all.count, 1)),
                        color: Theme.pink)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        ForEach(ViceCatalog.categories, id: \.name) { category in
                            Section {
                                LazyVGrid(columns: [GridItem(.flexible(), spacing: 16),
                                                    GridItem(.flexible(), spacing: 16)], spacing: 20) {
                                    ForEach(ViceCatalog.all.filter { $0.category == category.name }) { vice in
                                        Button { previewVice = vice } label: {
                                            ViceCard(vice: vice,
                                                     found: store.foundViceIDs.contains(vice.id))
                                        }
                                        .buttonStyle(PressButtonStyle())
                                    }
                                }
                                .padding(.horizontal, 20)
                                .padding(.bottom, Theme.tabClearance + 16)
                            } header: {
                                HStack {
                                    Text(tr(category.name))
                                        .font(Theme.font(16, .bold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text("\(ViceCatalog.all.filter { $0.category == category.name && store.foundViceIDs.contains($0.id) }.count)/\(category.count)")
                                        .font(Theme.font(12, .bold))
                                        .foregroundStyle(Theme.cyan)
                                    Spacer()
                                }
                                .padding(.horizontal, 20)
                                .padding(.vertical, 8)
                                .background(Theme.bg.opacity(0.96))
                                .id(category.name)
                            }
                        }
                    }
                }
                .onChange(of: jumpCategory) { _, category in
                    guard let category else { return }
                    withAnimation(Theme.easeOut(0.32)) { proxy.scrollTo(category, anchor: .top) }
                    jumpCategory = nil
                }
            }
        }
    }
}

struct GarageCard: View {
    let vehicle: ScannedVehicle

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Fixed aspect ratio inside the card padding; the photo
            // is clipped to this box and can never cover the text.
            VehiclePhotoView(vehicle: vehicle, cornerRadius: 12)
                .aspectRatio(4 / 3, contentMode: .fit)
                .frame(maxWidth: .infinity)
            Text(vehicle.title)
                .font(Theme.font(15, .bold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .multilineTextAlignment(.leading)
                // Reserve two title lines so every card in a row
                // lines up regardless of name length.
                .frame(height: 38, alignment: .topLeading)
            Text(tr(vehicle.category))
                .font(Theme.font(13, .bold))
                .foregroundStyle(Theme.cyan)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(Theme.money(vehicle.totalValueUSD))
                .font(Theme.display(18, .heavy))
                .tracking(L10n.tracking(-0.5))
                .foregroundStyle(Theme.mint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if vehicle.viceBonusUSD > 0 {
                ViceBonusText(bonusUSD: vehicle.viceBonusUSD)
            }
            if vehicle.displayRarityTier != "Common" {
                Text(trf("%@ rarity", tr(vehicle.displayRarityTier)))
                    .font(Theme.font(12, .bold))
                    .foregroundStyle(Theme.goldPale)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        // Stretch to the grid row height (tallest card) so row
        // mates share one card height and never overlap.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius)
            .stroke(Theme.hairline, lineWidth: 1))
    }
}

struct ViceCard: View {
    let vice: ViceVehicle
    let found: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(LinearGradient(colors: [Theme.raised, Theme.navyCard],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(height: 104)
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .stroke(found ? Theme.mint.opacity(0.55) : Theme.hairline,
                                lineWidth: 1.2))
                VehicleSilhouette(category: vice.category, found: found)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 20)
                    .frame(height: 104)
                if !found {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.gold)
                        .padding(12)
                }
            }
            Text(vice.fictionalName)
                .font(Theme.font(15, .bold))
                .foregroundStyle(found ? Theme.textPrimary : Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(vice.realName)
                .font(Theme.font(13))
                .foregroundStyle(Theme.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Tap-a-Vice-card preview: large silhouette on the raised surface.
struct VicePreviewOverlay: View {
    let vice: ViceVehicle
    let foundVehicle: ScannedVehicle?
    var onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.72).ignoresSafeArea()
                .onTapGesture { onClose() }
            VStack(spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    Theme.raised
                    VehicleSilhouette(category: vice.category, found: foundVehicle != nil)
                        .padding(.horizontal, 32)
                        .padding(.vertical, 44)
                    CloseButton { onClose() }
                        .padding(16)
                }
                .frame(height: 260)

                VStack(alignment: .leading, spacing: 8) {
                    Text(vice.fictionalName)
                        .font(Theme.display(24, .heavy))
                        .foregroundStyle(Theme.textPrimary)
                    Text(vice.realName)
                        .font(Theme.font(15))
                        .foregroundStyle(Theme.textSecondary)
                    HStack(spacing: 8) {
                        CategoryLabel(category: vice.category)
                        if foundVehicle == nil {
                            Label(tr("Not found yet"), systemImage: "lock")
                                .font(Theme.font(13))
                                .foregroundStyle(Theme.textMuted)
                        }
                    }
                    .padding(.top, 4)
                    if let found = foundVehicle {
                        Divider().background(Theme.hairline).padding(.vertical, 8)
                        HStack {
                            Text(tr("Garage value")).foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Text(Theme.money(found.totalValueUSD))
                                .font(Theme.display(18, .heavy))
                                .foregroundStyle(Theme.mint)
                        }
                        HStack {
                            Text(tr("Status")).foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Text(tr("In your garage"))
                                .font(Theme.font(13, .bold))
                                .foregroundStyle(Theme.mint)
                        }
                        .font(Theme.font(14))
                    } else {
                        Text(trf("Scan a %@ to add this Vice vehicle to your garage with a +25% bonus.", vice.realName))
                            .font(Theme.font(14))
                            .foregroundStyle(Theme.textSecondary)
                            .padding(.top, 8)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card)
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.sheetRadius))
            .overlay(RoundedRectangle(cornerRadius: Theme.sheetRadius)
                .stroke(Theme.cyan.opacity(0.5), lineWidth: 1.5))
            .shadow(color: Color.black.opacity(0.45), radius: 16)
            .padding(.horizontal, Theme.pagePadding)
        }
    }
}


// MARK: - Collection progress + first-scan tips

/// Thin progress bar in the navy/mint/gold system.
struct ProgressBar: View {
    let fraction: Double
    var color: Color = Theme.mint

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.raised)
                Capsule().fill(LinearGradient(
                    colors: [color, Theme.mint],
                    startPoint: .leading, endPoint: .trailing))
                    .frame(width: geo.size.width
                           * CGFloat(min(max(fraction, 0), 1)))
            }
        }
        .frame(height: 7)
    }
}

/// Collection progress from real scans only: scans, unique
/// models, World First claims, counts by rarity, and Vice
/// catalog progress (found / 176). Any real car counts toward
/// rarity and unique models, Vice or not — the catalog bar is
/// labelled as the Vice catalog so the two are never confused.
struct CollectionProgressCard: View {
    @EnvironmentObject var store: AppStore

    private var viceTotal: Int { ViceCatalog.all.count }
    private var viceFound: Int { store.foundViceIDs.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("Collection"))
                    .font(Theme.display(19, .heavy))
                    .tracking(L10n.tracking(-0.5))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(trf("%@ scans · %@ models",
                         "\(store.realScanCount)",
                         "\(store.uniqueModelCount)"))
                    .font(Theme.font(13, .bold))
                    .foregroundStyle(Theme.cyan)
            }

            HStack(spacing: 8) {
                ForEach(store.rarityCounts) { entry in
                    rarityChip(entry)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(tr("Vice Vehicles catalog"))
                        .font(Theme.font(13, .bold))
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text(trf("%@/%@ found", "\(viceFound)", "\(viceTotal)"))
                        .font(Theme.font(13, .bold))
                        .foregroundStyle(Theme.pink)
                }
                ProgressBar(fraction: Double(viceFound)
                            / Double(max(viceTotal, 1)),
                            color: Theme.pink)
                if store.worldFirstCount > 0 {
                    HStack(spacing: 6) {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Theme.gold)
                        Text(trf("%@ World First claim(s) held",
                                 "\(store.worldFirstCount)"))
                            .font(Theme.font(13, .bold))
                            .foregroundStyle(Theme.goldPale)
                    }
                    .padding(.top, 2)
                }
            }
        }
        .padding(16)
        .cardSurface()
    }

    private func rarityChip(_ entry: AppStore.RarityCount) -> some View {
        let color: Color = {
            switch entry.tier {
            case "Legendary": return Theme.gold
            case "Epic": return Theme.pink
            case "Rare": return Theme.cyan
            default: return Theme.textMuted
            }
        }()
        return VStack(spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: "diamond.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(color)
                Text("\(entry.count)")
                    .font(Theme.display(17, .heavy))
                    .foregroundStyle(entry.count > 0
                                     ? Theme.textPrimary : Theme.textMuted)
            }
            Text(tr(entry.tier))
                .font(Theme.font(11, .bold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: Theme.controlRadius)
            .fill(Theme.raised.opacity(entry.count > 0 ? 1 : 0.45)))
        .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
            .stroke(color.opacity(entry.count > 0 ? 0.55 : 0.2), lineWidth: 1))
    }
}

/// The three tips that get a first scan to succeed. Shared by the
/// scanner coach card and the empty garage. Camera only — there
/// is deliberately no demo or photo-library shortcut here.
struct FirstScanTips: View {
    var compact: Bool = false

    private var tips: [(String, String)] {
        [("viewfinder",
          tr("Frame the whole car, side or three-quarter view, inside the brackets.")),
         ("sun.max.fill",
          tr("Good light helps: avoid glare, deep shadow and shooting into the sun.")),
         ("hand.tap.fill",
          tr("Press and hold the mint scan button for 1 second to lock."))]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 12) {
            ForEach(Array(tips.enumerated()), id: \.offset) { _, tip in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: tip.0)
                        .font(.system(size: compact ? 15 : 17, weight: .bold))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 24)
                    Text(tip.1)
                        .font(Theme.font(compact ? 13 : 14, .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

// MARK: - Couch daily car challenge
//
// Playable from the couch, no camera needed: one deterministic
// Vice-catalog car a day, silhouette + honest clues, four choices,
// one guess. Couch points are a separate practice score — they
// NEVER add garage value, scans, or World First claims, and the
// card says so. That keeps the scanner economy honest while
// giving drivers a daily reason to open the app indoors.
struct CouchCar: Identifiable {
    let id: String; let realName: String; let category: String
    let seats: Int; let origin: String; let credit: String
    static let all: [CouchCar] = [
        .init(id: "mustang", realName: "Ford Mustang GT", category: "Coupes", seats: 4, origin: "American", credit: "Ermell · CC BY-SA 4.0"),
        .init(id: "porsche911", realName: "Porsche 911 Carrera", category: "Sports", seats: 4, origin: "German", credit: "David Villarreal Fernández · CC BY-SA 2.0"),
        .init(id: "wrangler", realName: "Jeep Wrangler", category: "Off-Road", seats: 5, origin: "American", credit: "Alexander Migl · CC BY-SA 4.0"),
        .init(id: "model3", realName: "Tesla Model 3", category: "Sedans", seats: 5, origin: "American", credit: "Alexander-93 · CC BY-SA 4.0"),
        .init(id: "f150", realName: "Ford F-150 Lightning", category: "Utility", seats: 5, origin: "American", credit: "Mariordo (Mario Roberto Durán Ortiz) · CC BY-SA 4.0"),
        .init(id: "corvette", realName: "Chevrolet Corvette", category: "Sports", seats: 2, origin: "American", credit: "Alexander Migl · CC BY-SA 4.0"),
        .init(id: "gclass", realName: "Mercedes-Benz G-Class", category: "SUVs", seats: 5, origin: "German", credit: "Alexander-93 · CC BY-SA 4.0"),
        .init(id: "miata", realName: "Mazda MX-5 Miata", category: "Sports", seats: 2, origin: "Japanese", credit: "Johannes Maximilian · CC BY-SA 4.0"),
        .init(id: "charger", realName: "Dodge Charger SRT", category: "Muscle", seats: 5, origin: "American", credit: "HJUdall · CC0"),
        .init(id: "beetle", realName: "Volkswagen New Beetle", category: "Compacts", seats: 4, origin: "German", credit: "Vauxford · CC BY-SA 4.0"),
        .init(id: "mini", realName: "Classic Mini", category: "Compacts", seats: 4, origin: "British", credit: "DeFacto · CC BY-SA 2.5"),
    ]
}

struct CouchChallengeCard: View {
    @AppStorage("couchLastDay") private var lastDay = ""
    @AppStorage("couchLastPick") private var lastPick = ""
    @AppStorage("couchPoints") private var points = 0
    @AppStorage("couchPlayed") private var played = 0
    @AppStorage("couchCorrect") private var correctCount = 0

    private var today: String { DayKey.today }

    /// Deterministic daily pick + 3 same-category distractors.
    private var challenge: (answer: CouchCar, choices: [CouchCar]) {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in ("couch|" + today).utf8 {
            hash ^= UInt64(byte); hash = hash &* 0x100000001b3
        }
        var rng = SeededRNG(seed: hash)
        let all = CouchCar.all
        let answer = all[Int(rng.next() % UInt64(max(all.count, 1)))]
        var pool = all.filter { $0.category == answer.category && $0.id != answer.id }
        if pool.count < 3 { pool = all.filter { $0.id != answer.id } }
        var picks: [CouchCar] = []
        while picks.count < 3, !pool.isEmpty {
            picks.append(pool.remove(at: Int(rng.next() % UInt64(pool.count))))
        }
        var choices = picks + [answer]
        for i in stride(from: choices.count - 1, through: 1, by: -1) {
            choices.swapAt(i, Int(rng.next() % UInt64(i + 1)))
        }
        return (answer, choices)
    }

    private var answeredToday: Bool { lastDay == today }
    private var wasCorrect: Bool { answeredToday && lastPick == challenge.answer.id }

    var body: some View {
        let c = challenge
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sofa.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.gold)
                Text(tr("Daily couch challenge"))
                    .font(Theme.display(18, .heavy))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(trf("%@ pts", "\(points)"))
                    .font(Theme.font(13, .bold))
                    .foregroundStyle(Theme.gold)
            }
            Text(tr("Guess today's real car from its photo. Practice points only."))
                .font(Theme.font(13))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            // Real licensed photo (Wikimedia Commons, credit below),
            // never a drawn car. Slight blur until answered keeps
            // badges/plates from giving it away instantly.
            Image("CouchCar-\(c.answer.id)")
                .resizable().scaledToFill()
                .frame(height: 210).frame(maxWidth: .infinity)
                .clipped()
                .blur(radius: answeredToday ? 0 : 2.5)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.hairline, lineWidth: 1))
            Text(trf("Photo: %@ · Wikimedia Commons", c.answer.credit))
                .font(Theme.font(10)).foregroundStyle(Theme.textMuted)
                .lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: 8) {
                clue(tr(c.answer.category))
                clue(tr(bodyStyle(c.answer.category)))
                clue(trf("%@ seats", "\(c.answer.seats)"))
                clue(tr(c.answer.origin))
            }
            ForEach(c.choices) { choice in
                Button { pick(choice, answer: c.answer) } label: {
                    HStack {
                        Text(choice.realName)
                            .font(Theme.font(15, .bold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Spacer()
                        if answeredToday && choice.id == c.answer.id {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Theme.mint)
                        } else if answeredToday && choice.id == lastPick {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Theme.pink)
                        }
                    }
                    .padding(.horizontal, 14).frame(height: 46)
                    .background(RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.raised))
                    .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                        .stroke(answeredToday && choice.id == c.answer.id
                                ? Theme.mint.opacity(0.7) : Theme.hairline, lineWidth: 1.2))
                }
                .buttonStyle(PressButtonStyle())
                .disabled(answeredToday)
            }
            if answeredToday {
                Text(wasCorrect
                     ? trf("Correct — it was the %@. +100 couch points. New car tomorrow.", c.answer.realName)
                     : trf("It was the %@. New car tomorrow — scan a real one to grow your garage.", c.answer.realName))
                    .font(Theme.font(13, .bold))
                    .foregroundStyle(wasCorrect ? Theme.mint : Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    Text(trf("Couch record: %@/%@ correct", "\(correctCount)", "\(played)"))
                        .font(Theme.font(12, .bold)).foregroundStyle(Theme.textMuted)
                    Spacer()
                    ShareLink(item: trf("I %@ today's Grand Vault couch challenge. What car is this? Scan real cars and build your garage.", wasCorrect ? tr("solved") : tr("played"))) {
                        HStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.up")
                            Text(tr("Share")).font(Theme.font(13, .bold))
                        }.foregroundStyle(Theme.gold)
                    }
                }
            }
        }
        .padding(16)
        .cardSurface()
    }

    private func clue(_ text: String) -> some View {
        Text(text)
            .font(Theme.font(12, .bold))
            .foregroundStyle(Theme.cyan)
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 10).frame(height: 30)
            .background(Capsule().fill(Theme.raised))
            .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
    }

    private func bodyStyle(_ category: String) -> String {
        switch category {
        case "Super", "Sports": return "Low sports car"
        case "Coupes": return "2-door coupe"
        case "Muscle": return "Long-hood muscle"
        case "Sedans": return "4-door sedan"
        case "Compacts": return "Hatchback"
        case "SUVs": return "Tall SUV"
        case "Off-Road": return "Boxy 4x4"
        case "Vans": return "One-box van"
        case "Utility": return "Pickup truck"
        case "Emergency": return "Patrol SUV"
        case "Service": return "Box truck"
        case "Motorcycles": return "Motorcycle"
        case "Industrial": return "Work machine"
        default: return "Aircraft"
        }
    }

    private func origin(_ realName: String) -> String {
        let make = realName.split(separator: " ").first.map(String.init) ?? ""
        switch make {
        case "Ford","Chevrolet","Dodge","Jeep","Ram","GMC","Tesla","Cadillac","Chrysler","Pontiac","Plymouth","Buick","Oldsmobile","Mercury","AMC","Lincoln","Freightliner","Kenworth","Peterbilt","Caterpillar","John","Boston","Cessna","Harley-Davidson","Indian":
            return "American"
        case "BMW","Audi","Mercedes-Benz","Mercedes-AMG","Porsche","Volkswagen","Opel":
            return "German"
        case "Toyota","Lexus","Nissan","Honda","Mazda","Subaru","Suzuki","Infiniti","Acura","Mitsubishi","Yamaha","Kawasaki","Isuzu":
            return "Japanese"
        case "Hyundai","Kia","Genesis": return "Korean"
        case "Ferrari","Lamborghini","Maserati","Fiat","Alfa","Ducati": return "Italian"
        case "Jaguar","Land","Bentley","Aston","McLaren","Lotus","Mini","Triumph": return "British"
        case "Renault","Peugeot","Citroen","Alpine","Bugatti": return "French"
        case "Volvo","Koenigsegg": return "Swedish"
        default: return "Global"
        }
    }

    private func pick(_ choice: CouchCar, answer: CouchCar) {
        guard !answeredToday else { return }
        lastDay = today
        lastPick = choice.id
        played += 1
        if choice.id == answer.id {
            points += 100
            correctCount += 1
        }
    }
}
