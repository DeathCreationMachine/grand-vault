import Foundation

enum SignInProvider: String, Codable {
    case apple, google, email, guest
    var label: String {
        switch self {
        case .apple: return tr("Apple sign-in linked")
        case .google: return tr("Google sign-in linked")
        case .email: return tr("Email account linked")
        case .guest: return tr("Guest driver")
        }
    }
}

struct DriverProfile: Codable {
    var alias: String
    var provider: SignInProvider
    var referralCode: String
    var appleUserID: String?

    static func makeAlias() -> String {
        let hex = "0123456789abcdef"
        let suffix = (0..<9).map { _ in hex.randomElement()! }
        return "Driver-" + String(suffix)
    }
    static func makeReferralCode() -> String {
        let chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        return String((0..<8).map { _ in chars.randomElement()! })
    }
}

/// One scanned vehicle in the garage. Score is garage dollar value:
/// base value plus every bonus row actually earned (see ScoreEngine).
/// Breakdown fields are optional so garage JSON saved by older builds
/// still decodes; for those cars the total is the previous
/// base + Vice bonus, unchanged.
struct ScannedVehicle: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var year: Int
    var make: String
    var model: String
    var trim: String
    var category: String
    var colorName: String
    /// Base value in dollars (identification/catalog estimate).
    var valueUSD: Int
    /// +25% Vice bonus in dollars, 0 when not a Vice vehicle.
    var viceBonusUSD: Int = 0
    var viceID: String?
    var viceName: String?
    var weightKg: Int
    var powerHp: Int
    var torqueNm: Int
    var zeroTo100: Double
    var topSpeedKmh: Int
    var seats: Int
    var scannedAt: Date = Date()
    /// File name inside Documents/ScanPhotos, or bundled asset name.
    var photoFileName: String?
    var bundledPhotoName: String?
    var isDemo: Bool = false
    var confidence: Double = 0
    /// 8x8 average perceptual hash of the scan photo (16 hex chars).
    /// Optional so garage JSON saved by older builds still decodes.
    /// Used only for the 90-second same-photo fair-play check.
    var photoHash: String?
    /// How this vehicle was identified (backend AI, own key, offline
    /// estimate, corrected by the user). Optional for old garage JSON.
    var sourceNote: String?

    // MARK: Score breakdown (2026-12-16; all optional for migration)
    /// +50% of base when the backend says this make/model had never
    /// been claimed before. Nil/0 = no World First row.
    var worldFirstBonusUSD: Int?
    /// Fixed rarity bonus ($2,500 / $7,500 / $15,000). Nil/0 = Common.
    var rarityBonusUSD: Int?
    /// "Rare" / "Epic" / "Legendary" when a rarity row was earned.
    var rarityTier: String?
    /// Streak bonus dollars earned at scan time (0/2/5/10% of base).
    var streakBonusUSD: Int?
    /// Streak length (consecutive scan days) on the day of this scan.
    var streakDaysAtScan: Int?
    /// "make|model" (lowercased) last sent to the World First claim
    /// endpoint for this record, so a correction only re-claims when
    /// the vehicle actually changed. Set only on a definitive
    /// backend answer, so an unreachable backend can be retried by
    /// correcting again.
    var claimedKey: String?

    /// Display name: make + model + trim, never the year. The AI
    /// cannot reliably tell the exact year from a photo (the same
    /// model looks identical for years), so the year estimate stays
    /// internal — it only feeds the value formula. Abdulrahman's
    /// call, 2026-12-16.
    var title: String {
        // Offline body-style estimates have no make; the model field
        // already reads e.g. "Sedan (estimate)" (stored English,
        // displayed translated).
        if make.isEmpty { return tr(model) }
        var parts = [make]
        if !model.isEmpty { parts.append(model) }
        let t = trim.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty && !model.lowercased().hasSuffix(t.lowercased()) {
            parts.append(t)
        }
        return parts.joined(separator: " ")
    }
    /// Same as title (kept for the result-card call sites).
    var shortTitle: String { title }
    /// Final total: base + earned bonus rows only.
    var totalValueUSD: Int {
        valueUSD + viceBonusUSD
            + (worldFirstBonusUSD ?? 0)
            + (rarityBonusUSD ?? 0)
            + (streakBonusUSD ?? 0)
    }
    var isVice: Bool { viceID != nil }
    /// Display rarity: the tier earned at scan time, derived from
    /// base value for older records that predate the breakdown.
    var displayRarityTier: String {
        rarityTier
            ?? ScoreEngine.rarity(base: valueUSD, category: category).tier
            ?? "Common"
    }
    var isWorldFirst: Bool { (worldFirstBonusUSD ?? 0) > 0 }
    var claimKey: String { "\(make.lowercased())|\(model.lowercased())" }
}

/// Result of an identification attempt (Grand Vault AI backend, the
/// user's own Scanner AI key, or the offline on-device estimate).
struct IdentificationResult {
    var year: Int
    var make: String
    var model: String
    var trim: String
    var category: String
    var colorName: String
    var valueUSD: Int
    var confidence: Double
    var isRealVehicle: Bool
    var candidates: [VehicleCatalogEntry] = []
    var sourceNote: String = ""
}

// MARK: - Score mechanics
//
// Exact rules (2026-12-16). Total = base + earned rows only, in this
// row order: Base Value, World First, Vice bonus, Rarity, Streak.
//  - World First: +50% of base, only when POST /claim says this
//    make/model had never been claimed (see Identification.swift).
//  - Vice bonus: +25% of base on a Vice catalog match.
//  - Rarity (from base value; category "Super" is always Legendary):
//    Common < $25k (no row), Rare $25k–<$60k +$2,500,
//    Epic $60k–<$120k +$7,500, Legendary >= $120k or Super +$15,000.
//  - Streak bonus: % of base by consecutive scan days —
//    3+ days +2%, 7+ days +5%, 14+ days +10% (cap).
// Percentages are rounded to whole dollars.
enum ScoreEngine {
    struct Breakdown {
        var worldFirstUSD: Int = 0
        var viceUSD: Int = 0
        var rarityUSD: Int = 0
        var rarityTier: String?
        var streakUSD: Int = 0
    }

    static func rarity(base: Int, category: String) -> (tier: String?, bonus: Int) {
        if category == "Super" || base >= 120_000 { return ("Legendary", 15_000) }
        if base >= 60_000 { return ("Epic", 7_500) }
        if base >= 25_000 { return ("Rare", 2_500) }
        return (nil, 0)
    }

    /// Streak bonus percent of base for a streak length in days.
    static func streakPercent(days: Int) -> Int {
        if days >= 14 { return 10 }
        if days >= 7 { return 5 }
        if days >= 3 { return 2 }
        return 0
    }

    /// Next streak milestone after `days`, for the banner copy:
    /// (days remaining, percent unlocked), nil at the +10% cap.
    static func nextStreakMilestone(days: Int) -> (daysLeft: Int, percent: Int)? {
        if days < 3 { return (3 - days, 2) }
        if days < 7 { return (7 - days, 5) }
        if days < 14 { return (14 - days, 10) }
        return nil
    }

    static func streakBannerSubtitle(days: Int) -> String {
        if let next = nextStreakMilestone(days: days) {
            if next.daysLeft == 1 {
                return trf("1 more day to +%@%", "\(next.percent)")
            }
            return trf("%@ more days to +%@%",
                       "\(next.daysLeft)", "\(next.percent)")
        }
        return tr("Max streak bonus +10%")
    }

    static func breakdown(base: Int, category: String, isVice: Bool,
                          worldFirst: Bool, streakDays: Int) -> Breakdown {
        let rarity = rarity(base: base, category: category)
        return Breakdown(
            worldFirstUSD: worldFirst ? roundedPercent(base, 50) : 0,
            viceUSD: isVice ? roundedPercent(base, 25) : 0,
            rarityUSD: rarity.bonus,
            rarityTier: rarity.tier,
            streakUSD: roundedPercent(base, streakPercent(days: streakDays)))
    }

    static func roundedPercent(_ base: Int, _ percent: Int) -> Int {
        Int((Double(base) * Double(percent) / 100).rounded())
    }

    /// Write a breakdown onto a vehicle record.
    static func apply(_ breakdown: Breakdown, streakDays: Int,
                      to vehicle: inout ScannedVehicle) {
        vehicle.worldFirstBonusUSD = breakdown.worldFirstUSD > 0 ? breakdown.worldFirstUSD : nil
        vehicle.viceBonusUSD = breakdown.viceUSD
        vehicle.rarityBonusUSD = breakdown.rarityUSD > 0 ? breakdown.rarityUSD : nil
        vehicle.rarityTier = breakdown.rarityTier
        vehicle.streakBonusUSD = breakdown.streakUSD > 0 ? breakdown.streakUSD : nil
        vehicle.streakDaysAtScan = streakDays
    }
}

// MARK: - Daily Bounties
//
// Three bounties per local calendar day, picked deterministically
// from the pool below with a seed derived from the date string, so
// they are the same all day and rotate daily. Progress is evaluated
// against today's stored scans. Each completed bounty credits
// +$1,000 once per day per bounty (persisted credited keys);
// credits accumulate in AppStore.bountyCreditUSD, are shown as a
// separate "Bounty credit" line in the garage, and are included in
// the garage total and leaderboard value. Old credits never expire.
struct Bounty: Identifiable {
    let id: String
    let title: String
    let target: Int
    /// Progress count from today's scans (capped at target for UI).
    let progress: ( [ScannedVehicle]) -> Int

    static let rewardUSD = 1_000

    static let pool: [Bounty] = [
        Bounty(id: "suv", title: "Scan an SUV", target: 1) { scans in
            scans.filter { $0.category == "SUVs" }.count
        },
        Bounty(id: "red", title: "Scan a red car", target: 1) { scans in
            scans.filter { $0.colorName.lowercased().contains("red") }.count
        },
        Bounty(id: "value50k", title: "Scan a car worth $50K+ base", target: 1) { scans in
            scans.filter { $0.valueUSD >= 50_000 }.count
        },
        Bounty(id: "vice", title: "Scan a Vice vehicle", target: 1) { scans in
            scans.filter { $0.isVice }.count
        },
        Bounty(id: "twoCars", title: "Scan 2 cars today", target: 2) { scans in
            scans.count
        },
        Bounty(id: "coupeSports", title: "Scan a coupe or sports car", target: 1) { scans in
            scans.filter { ["Coupes", "Sports", "Super"].contains($0.category) }.count
        },
        // Replaced the old "older than 2015" bounty 2026-12-16: the
        // year is no longer shown or trusted, so no bounty keys on it.
        Bounty(id: "white", title: "Scan a white car", target: 1) { scans in
            scans.filter { $0.colorName.lowercased().contains("white") }.count
        },
        Bounty(id: "sedan", title: "Scan a sedan", target: 1) { scans in
            scans.filter { $0.category == "Sedans" }.count
        },
        Bounty(id: "muscle", title: "Scan a muscle car", target: 1) { scans in
            scans.filter { $0.category == "Muscle" }.count
        }
    ]

    /// The 3 bounties for a local date ("yyyy-MM-dd"), deterministic.
    static func forDay(_ dayKey: String) -> [Bounty] {
        // FNV-1a hash of the date string as the shuffle seed.
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in dayKey.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        var rng = SeededRNG(seed: hash)
        var shuffled = pool
        // Fisher-Yates with the seeded RNG.
        for i in stride(from: shuffled.count - 1, through: 1, by: -1) {
            let j = Int(rng.next() % UInt64(i + 1))
            shuffled.swapAt(i, j)
        }
        return Array(shuffled.prefix(3))
    }
}

/// Local-calendar day key, e.g. "2026-12-16".
enum DayKey {
    static func string(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    static var today: String { string(for: Date()) }
}
