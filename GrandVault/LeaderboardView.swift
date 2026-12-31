import SwiftUI

/// Leaderboard tab, honest edition (1.2): there are no seeded or
/// sample rival drivers and no invented ranks. Until live
/// rankings exist, this screen shows only real things — your
/// garage value, scans, unique models and World First claims —
/// and says plainly that rankings are not live yet. World First
/// claims are real: the backend decides whether a make/model was
/// claimed before.
struct LeaderboardSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    /// True when shown as the Leaderboard tab.
    var embedded: Bool = false
    /// Lets the empty-state CTA jump straight to the scanner.
    var selectedTab: Binding<AppTab>?

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Theme.gold)
                        .shadow(color: Theme.gold.opacity(0.3), radius: 5)
                    Text(tr("Leaderboard"))
                        .font(Theme.display(26, .heavy))
                        .tracking(L10n.tracking(-0.5))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    if !embedded { CloseButton { dismiss() } }
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, embedded ? 16 : 20)
                .padding(.bottom, 16)

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if store.realScanCount > 0 {
                            ownGarageCard
                            worldFirstCard
                        } else {
                            emptyState
                        }
                        notLiveNotice
                        shareCard
                    }
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.bottom, Theme.tabClearance + 16)
                }
                if embedded {
                    AdBannerSlot()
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

    // MARK: Your real garage

    private var ownGarageCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.profile?.alias ?? tr("Driver"))
                        .font(Theme.font(16, .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(tr("Your garage"))
                        .font(Theme.font(13))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Text(Theme.money(store.garageTotalUSD))
                    .font(Theme.display(28, .heavy))
                    .tracking(L10n.tracking(-0.5))
                    .foregroundStyle(Theme.mint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: 16) {
                stat(label: tr("Scans"), value: "\(store.realScanCount)")
                stat(label: tr("Models"), value: "\(store.uniqueModelCount)")
                stat(label: tr("World First"), value: "\(store.worldFirstCount)")
                stat(label: tr("Streak"), value: "\(store.currentStreak)")
            }
            // Honest breakdown: where the total actually came from.
            VStack(alignment: .leading, spacing: 4) {
                breakdownRow(tr("Vehicles scanned"), Theme.money(store.vehiclesValueUSD))
                breakdownRow(tr("Bounty credit"), "+" + Theme.money(store.bountyCreditUSD))
                if let best = store.bestScan {
                    breakdownRow(tr("Best scan"), "\(best.title) · \(Theme.money(best.totalValueUSD))")
                }
                breakdownRow(tr("Vice Vehicles found"),
                             "\(store.viceFoundCount)/\(ViceCatalog.all.count)")
            }
            Text(tr("Real garage only · couch points never counted"))
                .font(Theme.font(12)).foregroundStyle(Theme.textMuted)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius)
            .stroke(Theme.mint.opacity(0.6), lineWidth: 1.5))
        .shadow(color: Theme.mint.opacity(0.15), radius: 8)
    }

    private func breakdownRow(_ label: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Text(label).font(Theme.font(13)).foregroundStyle(Theme.textSecondary)
            Spacer()
            Text(value).font(Theme.font(13, .bold)).foregroundStyle(Theme.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private func stat(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(Theme.display(19, .heavy))
                .foregroundStyle(Theme.textPrimary)
            Text(label)
                .font(Theme.font(12, .bold))
                .foregroundStyle(Theme.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// World First claims are the one global, server-decided
    /// standing that exists today — surface them honestly.
    private var worldFirstCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.gold)
            VStack(alignment: .leading, spacing: 4) {
                Text(store.worldFirstCount > 0
                     ? trf("You hold %@ World First claim(s)",
                           "\(store.worldFirstCount)")
                     : tr("No World First claims yet"))
                    .font(Theme.font(16, .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text(tr("First to scan a make and model claims it for +50% value."))
                    .font(Theme.font(14))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .cardSurface()
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(Theme.gold.opacity(0.16)).frame(width: 52, height: 52)
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Theme.gold)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Be the first on the board"))
                        .font(Theme.display(20, .heavy))
                        .tracking(L10n.tracking(-0.5))
                        .foregroundStyle(Theme.textPrimary)
                    Text(tr("Scan your first real car to start your garage."))
                        .font(Theme.font(14))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 16) {
                stat(label: tr("Scans"), value: "0")
                stat(label: tr("Models"), value: "0")
                stat(label: tr("World First"), value: "0")
                stat(label: tr("Vice Vehicles found"), value: "0/\(ViceCatalog.all.count)")
            }
            PrimaryButton(title: tr("Scan your first vehicle")) { goScan() }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    /// Plain honesty notice: no fake rivals, no invented rank.
    private var notLiveNotice: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "eye")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.cyan)
            Text(tr("Live rankings coming soon — no fake rivals, ever."))
                .font(Theme.font(13))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .cardSurface()
    }

    private var shareCard: some View {
        HStack(alignment: .center, spacing: 14) {
            Text(tr("Compare garages with a friend"))
                .font(Theme.font(14))
                .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 8)
            ShareLink(item: store.shareText) {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.gold)
                    Text(tr("Share")).font(Theme.font(15, .bold))
                }
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 16)
                .frame(height: 44)
                .raisedSurface()
            }
        }
        .padding(16)
        .cardSurface()
    }
}
