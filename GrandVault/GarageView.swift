import SwiftUI

/// Garage sheet: header + total, All / Vice Vehicles filters.
/// All = your scanned vehicles with their real scan photos.
/// Vice Vehicles = the 176-entry catalog, locked until found.
struct GarageSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    /// True when shown as the Garage tab (no close button, banner slot).
    var embedded: Bool = false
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
                        Text("Garage")
                            .font(Theme.display(28, .heavy))
                            .tracking(-0.5)
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Text(store.isShowingSample ? "Sample"
                             : Theme.money(store.displayedTotalUSD))
                            .font(Theme.display(19, .heavy))
                            .foregroundStyle(Theme.mint)
                    }
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.top, 16)
                    .padding(.bottom, 12)
                } else {
                    SheetHeader(title: "Garage",
                                trailing: Theme.money(store.displayedTotalUSD)) { dismiss() }
                }
                HStack(spacing: 12) {
                    FilterButton(title: "All", selected: filter == .all) { filter = .all }
                    FilterButton(title: "Vice Vehicles", selected: filter == .vice) { filter = .vice }
                    Spacer()
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.bottom, 12)

                if store.bountyCreditUSD > 0 && !store.isShowingSample {
                    HStack(spacing: 8) {
                        Image(systemName: "target")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.gold)
                        Text("Bounty credit")
                            .font(Theme.font(14, .bold))
                            .foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Text("+" + Theme.money(store.bountyCreditUSD))
                            .font(Theme.display(16, .heavy))
                            .foregroundStyle(Theme.gold)
                        Text("included in total")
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
            VehicleDetailSheet(vehicle: vehicle, isOwn: !store.isShowingSample)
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
                VStack(spacing: 20) {
                    Spacer()
                    Text("Your garage is empty.\nHold the scan button for 1 second on a real vehicle to add it here.")
                        .font(Theme.font(15))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                    PrimaryButton(title: "Start scanning") { if !embedded { dismiss() } }
                        .frame(width: 224)
                    Spacer()
                }
                .padding(.horizontal, 32)
            } else {
                ScrollView {
                    if store.isShowingSample {
                        HStack(spacing: 8) {
                            Image(systemName: "eye")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(Theme.cyan)
                            Text("Sample garage preview. Scan a real vehicle to start yours")
                                .font(Theme.font(13))
                                .foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Button("Hide") { store.showSampleGarage = false }
                                .font(Theme.font(13, .bold))
                                .foregroundStyle(Theme.mint)
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 12)
                    }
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

    // MARK: Vice catalog

    private var viceCatalog: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Vice Vehicles")
                        .font(Theme.display(19, .heavy))
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(store.foundViceIDs.count)/176 found")
                        .font(Theme.font(13, .bold))
                        .foregroundStyle(Theme.pink)
                }
                Spacer()
                Menu {
                    ForEach(ViceCatalog.categories, id: \.name) { category in
                        Button("\(category.name) (\(category.count))") {
                            jumpCategory = category.name
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text("Category")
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
                                    Text(category.name)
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
            Text(vehicle.category + (vehicle.isDemo ? " · Sample" : ""))
                .font(Theme.font(13, .bold))
                .foregroundStyle(Theme.cyan)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(Theme.money(vehicle.totalValueUSD))
                .font(Theme.display(18, .heavy))
                .tracking(-0.5)
                .foregroundStyle(Theme.mint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if vehicle.viceBonusUSD > 0 {
                ViceBonusText(bonusUSD: vehicle.viceBonusUSD)
            }
            if let tier = vehicle.rarityTier {
                Text("\(tier) rarity")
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
                            Label("Not found yet", systemImage: "lock")
                                .font(Theme.font(13))
                                .foregroundStyle(Theme.textMuted)
                        }
                    }
                    .padding(.top, 4)
                    if let found = foundVehicle {
                        Divider().background(Theme.hairline).padding(.vertical, 8)
                        HStack {
                            Text("Garage value").foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Text(Theme.money(found.totalValueUSD))
                                .font(Theme.display(18, .heavy))
                                .foregroundStyle(Theme.mint)
                        }
                        HStack {
                            Text("Status").foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Text("In your garage")
                                .font(Theme.font(13, .bold))
                                .foregroundStyle(Theme.mint)
                        }
                        .font(Theme.font(14))
                    } else {
                        Text("Scan a \(vice.realName) to add this Vice vehicle to your garage with a +25% bonus.")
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
