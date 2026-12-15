import SwiftUI

/// Leaderboard sheet: own status, referral banner, Top 50 ranked by
/// total garage value. Tap a driver to see their garage.
struct LeaderboardSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State private var showReferral = false
    @State private var selectedDriver: LeaderboardEntry?

    private var board: [LeaderboardEntry] { store.leaderboard }
    private var top50: [LeaderboardEntry] { Array(board.prefix(50)) }
    private var me: LeaderboardEntry? { board.first { $0.isYou } }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "trophy")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                    Text("Leaderboard")
                        .font(Theme.font(22, .medium))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    CloseButton { dismiss() }
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 20)
                .padding(.bottom, 16)

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        ownStatus
                        referralCard

                        Text("Top 50")
                            .font(Theme.font(17, .medium))
                            .foregroundStyle(Theme.textPrimary)
                            .padding(.top, 8)
                        HStack(spacing: 12) {
                            Text("Rank").frame(width: 40, alignment: .leading)
                            Text("Driver")
                            Spacer()
                            Text("Value")
                        }
                        .font(Theme.font(12))
                        .foregroundStyle(Theme.textMuted)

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
                    .padding(.bottom, 32)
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
                    .font(Theme.mono(17, .medium))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 40, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(me.alias)
                        .font(Theme.mono(15))
                        .foregroundStyle(Theme.textPrimary)
                    Text("Your garage · \(Theme.money(me.valueUSD))")
                        .font(Theme.font(13))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
            }
            .padding(16)
            .cardSurface()
        } else {
            PrimaryButton(title: "Scan your first vehicle") { dismiss() }
        }
    }

    private var referralCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 16) {
                Text("Refer a friend and you both get $1,000 added to your garage when they scan their first vehicle.")
                    .font(Theme.font(14))
                    .foregroundStyle(Theme.textSecondary)
                Spacer(minLength: 8)
                Button {
                    withAnimation(Theme.easeOut(0.24)) { showReferral.toggle() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "person.badge.plus")
                            .font(.system(size: 17, weight: .regular))
                            .foregroundStyle(Theme.textSecondary)
                        Text("Refer").font(Theme.font(15, .medium))
                    }
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .raisedSurface()
                }
                .buttonStyle(PressButtonStyle())
            }
            if showReferral {
                ReferralExpandView(link: store.referralLink)
            }
        }
        .padding(16)
        .cardSurface()
    }
}

/// Quiet list row: mono rank column, driver, mono value.
/// Top 3 rank numerals are tinted; nothing is filled or striped.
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
                .font(Theme.mono(14, rank <= 3 ? .medium : .regular))
                .foregroundStyle(rankColor)
                .frame(width: 40, alignment: .leading)
            Text(entry.alias + (entry.isYou ? " (you)" : ""))
                .font(Theme.mono(14))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
            Spacer()
            Text(Theme.moneyShort(entry.valueUSD))
                .font(Theme.mono(14))
                .foregroundStyle(Theme.textPrimary)
        }
        .padding(.horizontal, 12)
        .frame(height: 52)
        .background(entry.isYou ? Theme.raised : Color.clear)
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
                SheetHeader(title: driver.alias,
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
