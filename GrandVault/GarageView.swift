import SwiftUI

/// Garage sheet: header + total, All / Vice Vehicles filters.
/// All = your scanned vehicles with their real scan photos.
/// Vice Vehicles = the 176-entry catalog, locked until found.
struct GarageSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State private var filter: Filter = .all
    @State private var selectedVehicle: ScannedVehicle?
    @State private var previewVice: ViceVehicle?
    @State private var jumpCategory: String?

    enum Filter { case all, vice }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                SheetHeader(title: "Garage",
                            trailing: Theme.money(store.displayedTotalUSD)) { dismiss() }
                HStack(spacing: 12) {
                    FilterButton(title: "All", selected: filter == .all) { filter = .all }
                    FilterButton(title: "Vice Vehicles", selected: filter == .vice) { filter = .vice }
                    Spacer()
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.bottom, 16)

                if filter == .all {
                    allGrid
                } else {
                    viceCatalog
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
                    PrimaryButton(title: "Start scanning") { dismiss() }
                        .frame(width: 224)
                    Spacer()
                }
                .padding(.horizontal, 32)
            } else {
                ScrollView {
                    if store.isShowingSample {
                        HStack(spacing: 8) {
                            Image(systemName: "eye")
                                .font(.system(size: 17, weight: .regular))
                                .foregroundStyle(Theme.textMuted)
                            Text("Sample garage preview. Scan a real vehicle to start yours")
                                .font(Theme.font(13))
                                .foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Button("Hide") { store.showSampleGarage = false }
                                .font(Theme.font(13, .medium))
                                .foregroundStyle(Theme.textPrimary)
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
                    .padding(.bottom, 32)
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
                        .font(Theme.font(17, .medium))
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(store.foundViceIDs.count)/176 found")
                        .font(Theme.mono(13))
                        .foregroundStyle(Theme.textMuted)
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
                            .font(Theme.font(14, .medium))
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
                                .padding(.bottom, 24)
                            } header: {
                                HStack {
                                    Text(category.name)
                                        .font(Theme.font(15, .medium))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text("\(ViceCatalog.all.filter { $0.category == category.name && store.foundViceIDs.contains($0.id) }.count)/\(category.count)")
                                        .font(Theme.mono(12))
                                        .foregroundStyle(Theme.textMuted)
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
            VehiclePhotoView(vehicle: vehicle)
                .frame(height: 120)
                .frame(maxWidth: .infinity)
            Text(vehicle.title)
                .font(Theme.font(15, .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(vehicle.category + (vehicle.isDemo ? " · Demo" : ""))
                .font(Theme.font(13))
                .foregroundStyle(Theme.textSecondary)
            Text(Theme.money(vehicle.totalValueUSD))
                .font(Theme.mono(15, .medium))
                .foregroundStyle(Theme.textPrimary)
            if vehicle.viceBonusUSD > 0 {
                ViceBonusText(bonusUSD: vehicle.viceBonusUSD)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ViceCard: View {
    let vice: ViceVehicle
    let found: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Theme.raised)
                    .frame(height: 104)
                VehicleSilhouette(category: vice.category, found: found)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 20)
                    .frame(height: 104)
                if !found {
                    Image(systemName: "lock")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(Theme.textMuted)
                        .padding(12)
                }
            }
            Text(vice.fictionalName)
                .font(Theme.font(15, .medium))
                .foregroundStyle(found ? Theme.textPrimary : Theme.textSecondary)
                .lineLimit(1)
            Text(vice.realName)
                .font(Theme.font(13))
                .foregroundStyle(Theme.textMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                        .font(Theme.font(22, .medium))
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
                                .font(Theme.mono(16, .medium))
                                .foregroundStyle(Theme.textPrimary)
                        }
                        HStack {
                            Text("Scanned").foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Text(found.scannedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(Theme.mono(13))
                                .foregroundStyle(Theme.textPrimary)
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
            .overlay(RoundedRectangle(cornerRadius: Theme.sheetRadius).stroke(Theme.hairline, lineWidth: 1))
            .padding(.horizontal, Theme.pagePadding)
        }
    }
}
