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
                        Text(vehicle.title + (vehicle.trim.isEmpty ? "" : " \(vehicle.trim)"))
                            .font(Theme.font(24, .medium))
                            .foregroundStyle(Theme.textPrimary)
                        HStack(spacing: 12) {
                            CategoryLabel(category: vehicle.category)
                            if vehicle.isDemo {
                                Text("Demo scan")
                                    .font(Theme.font(13))
                                    .foregroundStyle(Theme.textMuted)
                            }
                            if !vehicle.colorName.isEmpty && vehicle.colorName != "—" {
                                Text(vehicle.colorName)
                                    .font(Theme.font(13))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }

                        if let sourceNote = vehicle.sourceNote, !sourceNote.isEmpty {
                            Text(sourceNote)
                                .font(Theme.font(13))
                                .foregroundStyle(Theme.textMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        VStack(spacing: 0) {
                            statRow("Curb weight", "\(vehicle.weightKg) kg")
                            statRow("Power", "\(vehicle.powerHp) hp")
                            statRow("Torque", "\(vehicle.torqueNm) Nm")
                            statRow("0–100 km/h", String(format: "%.1f s", vehicle.zeroTo100))
                            statRow("Top speed", "\(vehicle.topSpeedKmh) km/h")
                            statRow("Seats", "\(vehicle.seats)")
                        }

                        if let vice {
                            Button { previewVice = vice } label: {
                                HStack(spacing: 12) {
                                    Text("Vice")
                                        .font(Theme.font(13, .medium))
                                        .foregroundStyle(Theme.accent)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(vice.fictionalName)
                                            .font(Theme.font(15, .medium))
                                            .foregroundStyle(Theme.textPrimary)
                                        Text("Vice vehicle · +25% bonus")
                                            .font(Theme.font(13))
                                            .foregroundStyle(Theme.textSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 13, weight: .regular))
                                        .foregroundStyle(Theme.textMuted)
                                }
                                .padding(16)
                                .cardSurface()
                            }
                            .buttonStyle(PressButtonStyle())
                        }

                        Divider().background(Theme.hairline)

                        HStack(alignment: .firstTextBaseline) {
                            Text("Vehicle value")
                                .font(Theme.font(15))
                                .foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Text(Theme.money(vehicle.totalValueUSD))
                                .font(Theme.mono(28, .medium))
                                .foregroundStyle(Theme.textPrimary)
                        }
                        if vehicle.viceBonusUSD > 0 {
                            HStack {
                                Text("Includes \(Theme.money(vehicle.valueUSD)) + bonus")
                                    .font(Theme.font(13))
                                    .foregroundStyle(Theme.textSecondary)
                                Spacer()
                                ViceBonusText(bonusUSD: vehicle.viceBonusUSD)
                            }
                        }

                        if isOwn {
                            Text("Scanned \(vehicle.scannedAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(Theme.mono(13))
                                .foregroundStyle(Theme.textMuted)
                        }

                        PrimaryButton(title: "Back to garage") { dismiss() }
                            .padding(.top, 8)

                        if isOwn {
                            Button(role: .destructive) {
                                confirmDelete = true
                            } label: {
                                Text("Delete this scan")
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
        .confirmationDialog("Delete this scan?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Delete scan", role: .destructive) {
                store.delete(vehicle)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The vehicle and its photo will be removed from your garage.")
        }
    }

    private func statRow(_ label: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(label)
                    .font(Theme.font(15))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Text(value)
                    .font(Theme.mono(15))
                    .foregroundStyle(Theme.textPrimary)
            }
            .padding(.vertical, 12)
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }
}
