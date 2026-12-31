import SwiftUI
import UIKit

/// Shareable scan trophy card (1.2): a fixed 4:5 portrait card
/// rendered with ImageRenderer at 2x (1080x1350) and shared as an
/// image through the system share sheet. It shows only what the
/// scan actually earned — the real scan photo when there is one
/// (silhouette otherwise, never a stock photo passed off as the
/// scan), make + model, vehicle value, rarity, any World First
/// claim, and the garage total at share time.
struct TrophyCardView: View {
    let vehicle: ScannedVehicle
    let photo: UIImage?
    let garageTotalUSD: Int

    /// Make + model only (no trim, no year — same honesty rule as
    /// the result card). Offline estimates have no make; their
    /// model field already reads e.g. "Sedan (estimate)".
    private var makeModel: String {
        if vehicle.make.isEmpty { return tr(vehicle.model) }
        return vehicle.model.isEmpty
            ? vehicle.make
            : "\(vehicle.make) \(vehicle.model)"
    }

    private var rarityTier: String {
        vehicle.rarityTier
            ?? ScoreEngine.rarity(base: vehicle.valueUSD,
                                  category: vehicle.category).tier
            ?? "Common"
    }

    private var rarityColor: Color {
        switch rarityTier {
        case "Legendary": return Theme.gold
        case "Epic": return Theme.pink
        case "Rare": return Theme.cyan
        default: return Theme.textSecondary
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            photoArea
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    LogoTile(size: 40)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Grand Vault")
                            .font(Theme.display(19, .heavy))
                            .tracking(L10n.tracking(-0.5))
                            .foregroundStyle(Theme.textPrimary)
                        Text(tr("CAR SCANNER"))
                            .font(Theme.font(10, .bold))
                            .tracking(L10n.tracking(3))
                            .foregroundStyle(Theme.cyan)
                    }
                    Spacer()
                    rarityBadge
                }

                Text(makeModel)
                    .font(Theme.display(34, .heavy))
                    .tracking(L10n.tracking(-0.5))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.65)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Vehicle value"))
                            .font(Theme.font(12, .bold))
                            .foregroundStyle(Theme.textMuted)
                        Text(Theme.money(vehicle.totalValueUSD))
                            .font(Theme.display(36, .heavy))
                            .tracking(L10n.tracking(-1))
                            .foregroundStyle(Theme.mint)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(tr("My garage"))
                            .font(Theme.font(12, .bold))
                            .foregroundStyle(Theme.textMuted)
                        Text(Theme.money(garageTotalUSD))
                            .font(Theme.display(24, .heavy))
                            .tracking(L10n.tracking(-0.5))
                            .foregroundStyle(Theme.gold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                }

                HStack(spacing: 8) {
                    if vehicle.isVice {
                        badge(icon: "bolt.fill", text: tr("Vice vehicle +25%"), color: Theme.pink)
                    }
                    if let days = vehicle.streakDaysAtScan, days >= 3 {
                        badge(icon: "flame.fill", text: trf("%@-day streak", "\(days)"), color: Theme.gold)
                    }
                    badge(icon: "camera.fill", text: tr("Real camera scan"), color: Theme.cyan)
                }

                if (vehicle.worldFirstBonusUSD ?? 0) > 0 {
                    HStack(spacing: 8) {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Theme.gold)
                        Text(tr("World First — first to claim this car"))
                            .font(Theme.font(15, .bold))
                            .foregroundStyle(Theme.goldPale)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .background(Capsule().fill(Theme.gold.opacity(0.14)))
                    .overlay(Capsule().stroke(Theme.gold.opacity(0.55), lineWidth: 1.2))
                }

                Text(tr("What car is this? Scanned with Grand Vault: Car Scanner · AI value estimate"))
                    .font(Theme.font(12, .semibold))
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(26)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 540, height: 675)
        .background(Theme.bg)
        .overlay(Rectangle().stroke(Theme.hairline, lineWidth: 2))
        .environment(\.layoutDirection, L10n.lang.layoutDirection)
    }

    private var photoArea: some View {
        Color.clear
            .frame(width: 540, height: 340)
            .overlay {
                if let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        LinearGradient(colors: [Theme.raised, Theme.navyCard],
                                       startPoint: .topLeading,
                                       endPoint: .bottomTrailing)
                        VehicleSilhouette(category: vehicle.category,
                                          found: vehicle.isVice)
                            .padding(.horizontal, 90)
                            .padding(.vertical, 70)
                    }
                }
            }
            .clipped()
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [.clear, Theme.bg],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 56)
            }
    }

    private func badge(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 11, weight: .bold))
            Text(text).font(Theme.font(12, .bold)).lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10).frame(height: 30)
        .background(Capsule().fill(Theme.card))
        .overlay(Capsule().stroke(color.opacity(0.55), lineWidth: 1))
    }

    private var rarityBadge: some View {
        HStack(spacing: 6) {
            Image(systemName: "diamond.fill")
                .font(.system(size: 13, weight: .bold))
            Text(trf("%@ rarity", tr(rarityTier)))
                .font(Theme.font(14, .bold))
                .lineLimit(1)
        }
        .foregroundStyle(rarityColor)
        .padding(.horizontal, 13)
        .frame(height: 36)
        .background(Capsule().fill(Theme.card))
        .overlay(Capsule().stroke(rarityColor.opacity(0.6), lineWidth: 1.2))
    }
}

/// "Share trophy card" button: opens a preview sheet with the
/// rendered card and a share action, so the driver sees exactly
/// what will be posted. Used on the scan result card and the
/// garage vehicle detail.
struct ShareTrophyButton: View {
    @EnvironmentObject var store: AppStore
    let vehicle: ScannedVehicle
    var compact: Bool = false
    @State private var showShare = false

    var body: some View {
        Button { showShare = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.gold)
                Text(tr("Share trophy card"))
                    .font(Theme.font(compact ? 14 : 16, .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: compact ? nil : .infinity)
            .frame(height: compact ? 44 : 52)
            .background(RoundedRectangle(cornerRadius: Theme.controlRadius)
                .fill(Theme.raised))
            .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                .stroke(Theme.gold.opacity(0.55), lineWidth: 1.2))
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityLabel(tr("Share trophy card"))
        .sheet(isPresented: $showShare) {
            TrophyShareSheet(vehicle: vehicle)
                .environmentObject(store)
                .presentationDragIndicator(.hidden)
        }
    }
}

struct TrophyShareSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    let vehicle: ScannedVehicle
    @State private var rendered: UIImage?

    private var shareText: String {
        trf("I scanned a %@ worth %@ with Grand Vault: Car Scanner. My garage is worth %@.",
            vehicle.title, Theme.money(vehicle.totalValueUSD),
            Theme.money(store.garageTotalUSD))
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                SheetHeader(title: tr("Share trophy card")) { dismiss() }
                ScrollView {
                    VStack(spacing: 18) {
                        if let rendered {
                            Image(uiImage: rendered)
                                .resizable()
                                .scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: 18))
                                .overlay(RoundedRectangle(cornerRadius: 18)
                                    .stroke(Theme.gold.opacity(0.5), lineWidth: 1.2))
                                .shadow(color: Theme.gold.opacity(0.18), radius: 16)
                        } else {
                            TrophyCardView(vehicle: vehicle,
                                           photo: store.sharePhoto(for: vehicle),
                                           garageTotalUSD: store.garageTotalUSD)
                                .scaleEffect(0.62)
                                .frame(width: 540 * 0.62, height: 675 * 0.62)
                        }
                        Text(tr("Your scan photo, value and garage total — ready to post anywhere."))
                            .font(Theme.font(14))
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                        if let rendered {
                            ShareLink(item: Image(uiImage: rendered),
                                      subject: Text("Grand Vault"),
                                      message: Text(shareText),
                                      preview: SharePreview(
                                        vehicle.title,
                                        image: Image(uiImage: rendered))) {
                                HStack(spacing: 8) {
                                    Image(systemName: "square.and.arrow.up")
                                        .font(.system(size: 17, weight: .bold))
                                    Text(tr("Share")).font(Theme.font(17, .bold))
                                }
                                .foregroundStyle(Theme.onPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                                .background(RoundedRectangle(
                                    cornerRadius: Theme.controlRadius)
                                    .fill(Theme.mint))
                                .shadow(color: Theme.mint.opacity(0.22), radius: 8)
                            }
                        } else {
                            ShareLink(item: shareText) {
                                Text(tr("Share")).font(Theme.font(17, .bold))
                            }
                        }
                    }
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.bottom, 32)
                }
            }
        }
        .onAppear { render() }
    }

    @MainActor
    private func render() {
        guard rendered == nil else { return }
        let card = TrophyCardView(vehicle: vehicle,
                                  photo: store.sharePhoto(for: vehicle),
                                  garageTotalUSD: store.garageTotalUSD)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 2
        rendered = renderer.uiImage
    }
}
