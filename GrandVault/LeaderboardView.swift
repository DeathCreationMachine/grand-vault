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
                    VStack(alignment: .leading, spacing: 16) {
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
            Text(tr("Every number here is your real garage. Couch-challenge points are practice only and are never counted."))
                .font(Theme.font(12)).foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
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
                Text(tr("Be the first driver anywhere to scan a make and model and you claim it for +50% value. Claims are checked by our service when you scan — scan a car nobody has claimed to take yours."))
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
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "trophy")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(Theme.gold)
            Text(tr("Be the first on the board"))
                .font(Theme.display(22, .heavy))
                .tracking(L10n.tracking(-0.5))
                .foregroundStyle(Theme.textPrimary)
            Text(tr("Your garage is empty, so there is nothing to rank yet. Scan your first real car — its value starts your garage, and if nobody has claimed that make and model, the World First is yours."))
                .font(Theme.font(15))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            PrimaryButton(title: tr("Scan your first vehicle")) { goScan() }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    /// Plain honesty notice: no fake rivals, no invented rank.
    private var notLiveNotice: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "eye")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.cyan)
            Text(tr("Live rankings are not here yet, so there are no rival drivers and no rank to show — we will not invent them. Everything above is your real garage. When rankings launch, your garage value is what will place you."))
                .font(Theme.font(13))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .cardSurface()
    }

    private var shareCard: some View {
        HStack(alignment: .center, spacing: 14) {
            Text(tr("Share Grand Vault with a friend and compare garages."))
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
