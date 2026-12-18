import SwiftUI

/// Leaderboard sheet: own status, referral banner, Top 50 ranked by
/// total garage value. Tap a driver to see their garage.
struct LeaderboardSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    /// True when shown as the Leaderboard tab.
    var embedded: Bool = false
    @State private var selectedDriver: LeaderboardEntry?

    private var board: [LeaderboardEntry] { store.leaderboard }
    private var top50: [LeaderboardEntry] { Array(board.prefix(50)) }
    private var me: LeaderboardEntry? { board.first { $0.isYou } }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Theme.gold)
                        .shadow(color: Theme.gold.opacity(0.3), radius: 5)
                    Text("Leaderboard")
                        .font(Theme.display(26, .heavy))
                        .tracking(-0.5)
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    if !embedded { CloseButton { dismiss() } }
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, embedded ? 16 : 20)
                .padding(.bottom, 16)

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        ownStatus
                        previewNotice
                        shareCard

                        Text("Top 50")
                            .font(Theme.display(20, .heavy))
                            .foregroundStyle(Theme.textPrimary)
                            .padding(.top, 8)
                        HStack(spacing: 12) {
                            Text("Rank").frame(width: 40, alignment: .leading)
                            Text("Driver")
                            Spacer()
                            Text("Value")
                        }
                        .font(Theme.font(12, .bold))
                        .foregroundStyle(Theme.cyan)

                        LazyVStack(spacing: 0) {
                            ForEach(top50) { entry in
                                let rank = store.rank(of: entry, in: board) ?? 0
                                Button { selectedDriver = entry } label: {
                                    LeaderboardRow(entry: entry, rank: rank)
                                }
                                .buttonStyle(PressButtonStyle())
                                Divider().background(Theme.hairline)
                            }
                            if let me, !top50.contains(where: { $0.isYou }) {
                                LeaderboardRow(entry: me,
                                               rank: store.rank(of: me, in: board) ?? 0)
                            }
                        }
                    }
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.bottom, Theme.tabClearance + 16)
                }
                if embedded {
                    AdBannerSlot()
                }
            }
        }
        .sheet(item: $selectedDriver) { driver in
            DriverGarageSheet(driver: driver)
                .environmentObject(store)
                .presentationDragIndicator(.hidden)
        }
    }

    @ViewBuilder
    private var ownStatus: some View {
        if let me, me.valueUSD > 0, let rank = store.rank(of: me, in: board) {
            HStack(spacing: 16) {
                Text("#\(rank)")
                    .font(Theme.display(20, .heavy))
                    .foregroundStyle(Theme.gold)
                    .frame(width: 40, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(me.alias)
                        .font(Theme.font(16, .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("Your garage · \(Theme.money(me.valueUSD))")
                        .font(Theme.font(13))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: Theme.cardRadius).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius)
                .stroke(Theme.mint.opacity(0.6), lineWidth: 1.5))
            .shadow(color: Theme.mint.opacity(0.15), radius: 8)
        } else {
            PrimaryButton(title: "Scan your first vehicle") { if !embedded { dismiss() } }
        }
    }

    /// Honest label: rivals are sample data until live rankings ship.
    private var previewNotice: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "eye")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.cyan)
            Text("Preview leaderboard. Rival drivers are sample data until live rankings launch — your garage value and rank against them are real.")
                .font(Theme.font(13))
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(14)
        .cardSurface()
    }

    private var shareCard: some View {
        HStack(alignment: .center, spacing: 14) {
            Text("Share Grand Vault with a friend and compare garages.")
                .font(Theme.font(14))
                .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 8)
            ShareLink(item: store.shareText) {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.gold)
                    Text("Share").font(Theme.font(15, .bold))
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

/// Ranked row: heavy rank numeral (gold/silver/bronze for the top
/// 3), driver, mint value. Your row is mint-tinted.
struct LeaderboardRow: View {
    let entry: LeaderboardEntry
    let rank: Int

    private var rankColor: Color {
        switch rank {
        case 1: return Theme.medalGold
        case 2: return Theme.medalSilver
        case 3: return Theme.medalBronze
        default: return Theme.textMuted
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Text("\(rank)")
                .font(Theme.display(rank <= 3 ? 18 : 15, .heavy))
                .foregroundStyle(rankColor)
                .frame(width: 40, alignment: .leading)
            Text(entry.alias + (entry.isYou ? " (you)" : ""))
                .font(Theme.font(14, .bold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
            Spacer()
            Text(Theme.moneyShort(entry.valueUSD))
                .font(Theme.display(16, .heavy))
                .foregroundStyle(entry.isYou ? Theme.mint : Theme.textPrimary)
        }
        .padding(.horizontal, 12)
        .frame(height: 52)
        .background(entry.isYou ? Theme.mint.opacity(0.14) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius))
    }
}

/// Another driver's garage: alias + total, cards in scan order, no filters.
struct DriverGarageSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    let driver: LeaderboardEntry
    @State private var selectedVehicle: ScannedVehicle?

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                SheetHeader(title: driver.isYou ? driver.alias : driver.alias + " · Sample",
                            trailing: Theme.money(driver.valueUSD)) { dismiss() }
                if driver.garage.isEmpty {
                    Spacer()
                    Text("No vehicles scanned yet")
                        .font(Theme.font(15))
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 16),
                                            GridItem(.flexible(), spacing: 16)], spacing: 20) {
                            ForEach(driver.garage) { vehicle in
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
        .sheet(item: $selectedVehicle) { vehicle in
            VehicleDetailSheet(vehicle: vehicle, isOwn: driver.isYou)
                .environmentObject(store)
                .presentationDragIndicator(.hidden)
        }
    }
}
