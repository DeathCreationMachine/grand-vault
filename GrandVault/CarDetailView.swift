import SwiftUI

/// Vehicle detail: photo, category, metric spec rows, Vice row,
/// value + bonus, back button. Own vehicles get date + delete.
struct VehicleDetailSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    let vehicle: ScannedVehicle
    var isOwn: Bool = true
    @State private var previewVice: ViceVehicle?
    @State private var confirmDelete = false

    private var vice: ViceVehicle? {
        guard let id = vehicle.viceID else { return nil }
        return ViceCatalog.all.first { $0.id == id }
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ZStack(alignment: .topTrailing) {
                        VehiclePhotoView(vehicle: vehicle, cornerRadius: 0)
                            .frame(height: 300)
                            .frame(maxWidth: .infinity)
                        CloseButton { dismiss() }
                            .padding(16)
                    }

                    VStack(alignment: .leading, spacing: 16) {
                        Text(vehicle.title)
                            .font(Theme.display(27, .heavy))
                            .tracking(L10n.tracking(-0.5))
                            .foregroundStyle(Theme.textPrimary)
                        HStack(spacing: 12) {
                            CategoryLabel(category: vehicle.category)
                            Text(trf("%@ rarity", tr(vehicle.displayRarityTier)))
                                .font(Theme.font(13, .bold))
                                .foregroundStyle(Theme.goldPale)
                            if !vehicle.colorName.isEmpty && vehicle.colorName != "—" {
                                Text(tr(vehicle.colorName))
                                    .font(Theme.font(13))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }

                        if let sourceNote = vehicle.sourceNote, !sourceNote.isEmpty {
                            Text(L10n.sourceNote(sourceNote))
                                .font(Theme.font(13))
                                .foregroundStyle(Theme.textMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Text(tr("Typical specs for this vehicle — estimates, not exact trim data."))
                            .font(Theme.font(12, .bold))
                            .foregroundStyle(Theme.textMuted)
                        VStack(spacing: 0) {
                            statRow(tr("Curb weight"), trf("%@ kg", "\(vehicle.weightKg)"))
                            statRow(tr("Power"), trf("%@ hp", "\(vehicle.powerHp)"))
                            statRow(tr("Torque"), trf("%@ Nm", "\(vehicle.torqueNm)"))
                            statRow(tr("0–100 km/h"), String(format: "%.1f s", vehicle.zeroTo100))
                            statRow(tr("Top speed"), trf("%@ km/h", "\(vehicle.topSpeedKmh)"))
                            statRow(tr("Seats"), "\(vehicle.seats)")
                        }

                        if let vice {
                            Button { previewVice = vice } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "gamecontroller.fill")
                                        .font(.system(size: 20, weight: .bold))
                                        .foregroundStyle(Theme.pink)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(vice.fictionalName)
                                            .font(Theme.font(16, .bold))
                                            .foregroundStyle(Theme.textPrimary)
                                        Text(tr("Vice vehicle · +25% bonus"))
                                            .font(Theme.font(13))
                                            .foregroundStyle(Theme.textSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 13, weight: .regular))
                                        .foregroundStyle(Theme.textMuted)
                                }
                                .padding(16)
                                .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(Theme.card))
                                .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius)
                                    .stroke(Theme.pink.opacity(0.55), lineWidth: 1.2))
                            }
                            .buttonStyle(PressButtonStyle())
                        }

                        Divider().background(Theme.hairline)

                        VStack(alignment: .leading, spacing: 12) {
                            Text(tr("Value breakdown"))
                                .font(Theme.display(18, .heavy))
                                .foregroundStyle(Theme.textPrimary)
                            BreakdownRows(vehicle: vehicle)
                            Rectangle().fill(Theme.hairline).frame(height: 1)
                            HStack(alignment: .firstTextBaseline) {
                                Text(tr("Vehicle value"))
                                    .font(Theme.font(15, .bold))
                                    .foregroundStyle(Theme.textSecondary)
                                Spacer()
                                Text(Theme.money(vehicle.totalValueUSD))
                                    .font(Theme.display(30, .heavy))
                                    .tracking(L10n.tracking(-0.5))
                                    .foregroundStyle(Theme.mint)
                                    .shadow(color: Theme.mint.opacity(0.2), radius: 6)
                            }
                        }
                        .padding(16)
                        .hudSurface(cut: 16)

                        if let days = vehicle.streakDaysAtScan, days >= 1 {
                            StreakBanner(days: days)
                        }

                        if isOwn && !vehicle.isDemo {
                            ShareTrophyButton(vehicle: vehicle)
                            Text(tr("In your garage"))
                                .font(Theme.mono(13))
                                .foregroundStyle(Theme.textMuted)
                        }

                        PrimaryButton(title: tr("Back to garage")) { dismiss() }
                            .padding(.top, 8)

                        if isOwn && !vehicle.isDemo {
                            Button(role: .destructive) {
                                confirmDelete = true
                            } label: {
                                Text(tr("Delete this scan"))
                                    .font(Theme.font(14))
                                    .foregroundStyle(Theme.danger)
                                    .frame(maxWidth: .infinity)
                            }
                            .padding(.top, 4)
                        }
                    }
                    .padding(Theme.pagePadding)
                }
            }
        }
        .overlay {
            if let vice = previewVice {
                VicePreviewOverlay(vice: vice, foundVehicle: vehicle) {
                    previewVice = nil
                }
            }
        }
        .confirmationDialog(tr("Delete this scan?"), isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button(tr("Delete scan"), role: .destructive) {
                store.delete(vehicle)
                dismiss()
            }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(tr("The vehicle and its photo will be removed from your garage."))
        }
    }

    private func statRow(_ label: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(label)
                    .font(Theme.font(15, .bold))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Text(value)
                    .font(Theme.font(15, .bold))
                    .foregroundStyle(Theme.textPrimary)
            }
            .padding(.vertical, 12)
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }
}
