import Foundation
import UIKit
import ImageIO

@MainActor
final class AppStore: ObservableObject {
    @Published var profile: DriverProfile?
    @Published var garage: [ScannedVehicle] = [] {
        didSet { saveGarage() }
    }
    /// First-run preview: sample vehicles shown until the first real scan.
    @Published var showSampleGarage: Bool = true {
        didSet { UserDefaults.standard.set(showSampleGarage, forKey: "showSampleGarage") }
    }
    @Published var referralBonusClaimed: Bool = false

    // MARK: Streak / bounties / device (2026-12-16 mechanics)
    /// Consecutive local-calendar days with at least one scan,
    /// as of `lastScanDayKey`. Use `currentStreak` for display:
    /// a streak whose last scan was before yesterday reads as 0.
    @Published var streakDays: Int = 0
    @Published var lastScanDayKey: String?
    /// Accumulated Daily Bounty credit (+$1,000 per completed
    /// bounty, once per day per bounty). Included in the garage
    /// total and leaderboard; never expires.
    @Published var bountyCreditUSD: Int = 0
    /// "yyyy-MM-dd|bountyID" keys already credited.
    @Published var creditedBountyKeys: Set<String> = []

    private let profileKey = "driverProfile"
    private let garageKey = "garageVehicles"

    /// Stable per-install UUID sent with World First claims so the
    /// backend can tell claimants apart. Not an account id.
    var deviceID: String {
        if let existing = UserDefaults.standard.string(forKey: "deviceID") {
            return existing
        }
        let fresh = UUID().uuidString
        UserDefaults.standard.set(fresh, forKey: "deviceID")
        return fresh
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: profileKey),
           let decoded = try? JSONDecoder().decode(DriverProfile.self, from: data) {
            profile = decoded
        }
        if let data = UserDefaults.standard.data(forKey: garageKey),
           let decoded = try? JSONDecoder().decode([ScannedVehicle].self, from: data) {
            garage = decoded
        }
        if UserDefaults.standard.object(forKey: "showSampleGarage") != nil {
            showSampleGarage = UserDefaults.standard.bool(forKey: "showSampleGarage")
        }
        referralBonusClaimed = UserDefaults.standard.bool(forKey: "referralBonusClaimed")
        streakDays = UserDefaults.standard.integer(forKey: "streakDays")
        lastScanDayKey = UserDefaults.standard.string(forKey: "lastScanDayKey")
        bountyCreditUSD = UserDefaults.standard.integer(forKey: "bountyCreditUSD")
        creditedBountyKeys = Set(UserDefaults.standard.stringArray(forKey: "creditedBountyKeys") ?? [])
        // Credit any of today's bounties already completed by scans
        // stored before this launch (e.g. first launch after update).
        evaluateBounties()
    }

    // MARK: - Streak

    /// Streak to display: the stored count if the last scan was
    /// today or yesterday, otherwise 0 (stale until the next scan).
    var currentStreak: Int {
        guard let lastScanDayKey else { return 0 }
        let today = DayKey.today
        if lastScanDayKey == today { return streakDays }
        let yesterday = DayKey.string(
            for: Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date())
        return lastScanDayKey == yesterday ? streakDays : 0
    }

    /// Record a scan today and return the streak length including
    /// today: same day keeps the count, yesterday + today
    /// increments, any longer gap (or first scan) resets to 1.
    @discardableResult
    func recordScanDay() -> Int {
        let today = DayKey.today
        if lastScanDayKey == today {
            if streakDays < 1 { streakDays = 1 }
        } else {
            let yesterday = DayKey.string(
                for: Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date())
            streakDays = (lastScanDayKey == yesterday) ? streakDays + 1 : 1
            lastScanDayKey = today
        }
        UserDefaults.standard.set(streakDays, forKey: "streakDays")
        UserDefaults.standard.set(lastScanDayKey, forKey: "lastScanDayKey")
        return streakDays
    }

    // MARK: - Daily Bounties

    var todaysScans: [ScannedVehicle] {
        let today = DayKey.today
        return garage.filter { !$0.isDemo && DayKey.string(for: $0.scannedAt) == today }
    }

    struct BountyState: Identifiable {
        var id: String { bounty.id }
        let bounty: Bounty
        let progress: Int
        var isComplete: Bool { progress >= bounty.target }
    }

    var todaysBounties: [BountyState] {
        let scans = todaysScans
        return Bounty.forDay(DayKey.today).map { bounty in
            BountyState(bounty: bounty,
                        progress: min(bounty.progress(scans), bounty.target))
        }
    }

    var completedBountyCount: Int { todaysBounties.filter { $0.isComplete }.count }

    /// Credit +$1,000 for each of today's bounties that is complete
    /// and not yet credited today. Called after every add/correction
    /// and on launch; the persisted credited keys make it idempotent.
    func evaluateBounties() {
        let today = DayKey.today
        var changed = false
        for state in todaysBounties where state.isComplete {
            let key = "\(today)|\(state.bounty.id)"
            if creditedBountyKeys.insert(key).inserted {
                bountyCreditUSD += Bounty.rewardUSD
                changed = true
            }
        }
        if changed {
            UserDefaults.standard.set(bountyCreditUSD, forKey: "bountyCreditUSD")
            UserDefaults.standard.set(Array(creditedBountyKeys), forKey: "creditedBountyKeys")
        }
    }


    // MARK: - Sign in / out

    func signIn(provider: SignInProvider, appleUserID: String? = nil) {
        if var existing = profile, existing.provider == provider {
            if let appleUserID { existing.appleUserID = appleUserID }
            profile = existing
        } else if profile == nil {
            profile = DriverProfile(alias: DriverProfile.makeAlias(),
                                    provider: provider,
                                    referralCode: DriverProfile.makeReferralCode(),
                                    appleUserID: appleUserID)
        } else {
            // Switching method keeps the same garage, new provider link.
            profile?.provider = provider
            if let appleUserID { profile?.appleUserID = appleUserID }
        }
        saveProfile()
    }

    func signOut() {
        profile = nil
        UserDefaults.standard.removeObject(forKey: profileKey)
    }

    private func saveProfile() {
        if let profile, let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: profileKey)
        }
    }

    private func saveGarage() {
        if let data = try? JSONEncoder().encode(garage) {
            UserDefaults.standard.set(data, forKey: garageKey)
        }
    }

    // MARK: - Garage

    /// Vehicles shown in the garage: real scans, or the labelled sample set
    /// before the first scan when the preview toggle is on.
    var displayedGarage: [ScannedVehicle] {
        if garage.isEmpty && showSampleGarage { return Self.sampleGarage }
        return garage
    }

    var isShowingSample: Bool { garage.isEmpty && showSampleGarage }

    /// Final totals: vehicle totals (base + earned bonus rows)
    /// plus accumulated bounty credit.
    /// Real scans only: sample vehicles never count toward the total,
    /// the leaderboard, streaks or bounties.
    var garageTotalUSD: Int {
        garage.filter { !$0.isDemo }.reduce(0) { $0 + $1.totalValueUSD } + bountyCreditUSD
    }
    var realScanCount: Int { garage.filter { !$0.isDemo }.count }
    var displayedTotalUSD: Int {
        isShowingSample
            ? displayedGarage.reduce(0) { $0 + $1.totalValueUSD }
            : garageTotalUSD
    }

    var foundViceIDs: Set<String> {
        Set(garage.filter { !$0.isDemo }.compactMap { $0.viceID })
    }

    /// Fair play: the same vehicle can be added once per 90 seconds.
    /// The check is image-based only — it blocks when a scan added in
    /// the last 90 seconds has a near-identical photo (perceptual hash
    /// Hamming distance <= 6). Make, model, year and colour never
    /// block, so two different cars of the same type scan back to
    /// back. Scans without a hash (older builds, demo) never block.
    func duplicateCooldown(for candidate: ScannedVehicle) -> TimeInterval? {
        guard let hash = candidate.photoHash else { return nil }
        let now = Date()
        let recent = garage
            .filter { now.timeIntervalSince($0.scannedAt) < 90 }
            .filter { PhotoHash.isSamePhoto($0.photoHash, hash) }
            .max { $0.scannedAt < $1.scannedAt }
        guard let recent else { return nil }
        let elapsed = now.timeIntervalSince(recent.scannedAt)
        return elapsed < 90 ? 90 - elapsed : nil
    }

    func add(_ vehicle: ScannedVehicle) {
        garage.insert(vehicle, at: 0)
        if showSampleGarage && !vehicle.isDemo { showSampleGarage = false }
        evaluateBounties()
        onGarageChanged?()
    }

    func replace(_ vehicle: ScannedVehicle) {
        if let idx = garage.firstIndex(where: { $0.id == vehicle.id }) {
            garage[idx] = vehicle
        }
        // A correction can complete a bounty (e.g. corrected to an SUV).
        evaluateBounties()
        onGarageChanged?()
    }

    func delete(_ vehicle: ScannedVehicle) {
        garage.removeAll { $0.id == vehicle.id }
        if let name = vehicle.photoFileName {
            try? FileManager.default.removeItem(at: Self.photoURL(name))
        }
        onGarageChanged?()
    }

    // MARK: - Scan photos (stored privately on device; a copy is sent
    // for identification only — see Identification.swift)

    static var photoDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("ScanPhotos", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func photoURL(_ name: String) -> URL {
        photoDirectory.appendingPathComponent(name)
    }

    func savePhoto(_ image: UIImage) -> String? {
        let name = UUID().uuidString + ".jpg"
        // Downscale before JPEG encode: encoding a full-res capture
        // on the main thread froze the result card animation.
        let maxSide: CGFloat = 1600
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let sized = scale < 1
            ? UIGraphicsImageRenderer(size: CGSize(width: image.size.width * scale,
                                                   height: image.size.height * scale))
                .image { _ in image.draw(in: CGRect(origin: .zero,
                    size: CGSize(width: image.size.width * scale,
                                 height: image.size.height * scale))) }
            : image
        guard let data = sized.jpegData(compressionQuality: 0.8) else { return nil }
        do {
            try data.write(to: Self.photoURL(name), options: .atomic)
            return name
        } catch { return nil }
    }

    /// Thumbnail cache: grid cells used to decode the full-res
    /// scan JPEG on every body evaluation, on the main thread.
    private var thumbnailCache: [String: UIImage] = [:]

    func photo(for vehicle: ScannedVehicle) -> UIImage? {
        let key = vehicle.photoFileName ?? vehicle.bundledPhotoName ?? ""
        if !key.isEmpty, let cached = thumbnailCache[key] { return cached }
        var image: UIImage?
        if let name = vehicle.photoFileName {
            image = Self.downsampled(Self.photoURL(name), maxPixel: 600)
        } else if let bundled = vehicle.bundledPhotoName {
            image = UIImage(named: bundled)
        }
        if let image, !key.isEmpty { thumbnailCache[key] = image }
        return image
    }

    private static func downsampled(_ url: URL, maxPixel: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return UIImage(cgImage: cg)
    }

    // MARK: - Account sync snapshot / merge / wipe

    /// Called after garage-changing actions so the app can upload a
    /// backup when signed in. Set by GrandVaultApp.
    var onGarageChanged: (() -> Void)?

    func snapshot() -> GarageSnapshot {
        GarageSnapshot(alias: profile?.alias ?? "Driver",
                       referralCode: profile?.referralCode ?? "",
                       vehicles: garage,
                       streakDays: streakDays,
                       lastScanDayKey: lastScanDayKey,
                       bountyCreditUSD: bountyCreditUSD,
                       creditedBountyKeys: Array(creditedBountyKeys),
                       garageValueUSD: garageTotalUSD)
    }

    /// Merge a restored backup into local state: union of vehicles
    /// by id (local copy wins), best streak/bounty figures kept.
    /// Returns true when anything changed.
    @discardableResult
    func mergeSnapshot(_ remote: GarageSnapshot) -> Bool {
        var changed = false
        let localIDs = Set(garage.map { $0.id })
        let restored = remote.vehicles.filter { !localIDs.contains($0.id) }
        if !restored.isEmpty {
            garage = (garage + restored).sorted { $0.scannedAt > $1.scannedAt }
            changed = true
        }
        if remote.bountyCreditUSD > bountyCreditUSD {
            bountyCreditUSD = remote.bountyCreditUSD
            UserDefaults.standard.set(bountyCreditUSD, forKey: "bountyCreditUSD")
            changed = true
        }
        let mergedKeys = creditedBountyKeys.union(remote.creditedBountyKeys)
        if mergedKeys != creditedBountyKeys {
            creditedBountyKeys = mergedKeys
            UserDefaults.standard.set(Array(creditedBountyKeys), forKey: "creditedBountyKeys")
            changed = true
        }
        if remote.streakDays > streakDays {
            streakDays = remote.streakDays
            lastScanDayKey = remote.lastScanDayKey
            UserDefaults.standard.set(streakDays, forKey: "streakDays")
            UserDefaults.standard.set(lastScanDayKey, forKey: "lastScanDayKey")
            changed = true
        }
        if profile == nil {
            profile = DriverProfile(alias: remote.alias, provider: .guest,
                                    referralCode: remote.referralCode.isEmpty
                                        ? DriverProfile.makeReferralCode()
                                        : remote.referralCode,
                                    appleUserID: nil)
            saveProfile()
            changed = true
        }
        if showSampleGarage && !garage.isEmpty { showSampleGarage = false }
        return changed
    }

    func updateAlias(_ alias: String) {
        let trimmed = alias.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, profile != nil else { return }
        profile?.alias = String(trimmed.prefix(24))
        saveProfile()
        onGarageChanged?()
    }

    /// Delete everything stored on this device: garage, photos,
    /// profile, streak/bounty state and the Scanner AI key.
    /// Account deletion on the server is separate (Settings).
    func wipeLocalData() {
        for vehicle in garage {
            if let name = vehicle.photoFileName {
                try? FileManager.default.removeItem(at: Self.photoURL(name))
            }
        }
        garage = []
        profile = nil
        streakDays = 0
        lastScanDayKey = nil
        bountyCreditUSD = 0
        creditedBountyKeys = []
        referralBonusClaimed = false
        showSampleGarage = true
        KeychainStore.deleteKey()
        let defaults = UserDefaults.standard
        for key in [profileKey, garageKey, "referralBonusClaimed", "streakDays",
                    "lastScanDayKey", "bountyCreditUSD", "creditedBountyKeys",
                    "scannerAISettings", "vpicMakesCache", "vpicMakesCacheDate",
                    "vpicModelsCache"] {
            defaults.removeObject(forKey: key)
        }
    }

    // MARK: - Sample garage (bundled photos, clearly labelled demo)

    static let sampleGarage: [ScannedVehicle] = [
        ScannedVehicle(year: 2023, make: "Toyota", model: "Corolla Cross", trim: "LE",
                       category: "SUVs", colorName: "Silver", valueUSD: 26000,
                       weightKg: 1450, powerHp: 169, torqueNm: 205, zeroTo100: 9.3,
                       topSpeedKmh: 180, seats: 5, bundledPhotoName: "DemoSUV",
                       isDemo: true, confidence: 0.82),
        ScannedVehicle(year: 2022, make: "Hyundai", model: "Sonata", trim: "SEL",
                       category: "Sedans", colorName: "Grey", valueUSD: 24000,
                       weightKg: 1500, powerHp: 191, torqueNm: 245, zeroTo100: 7.9,
                       topSpeedKmh: 210, seats: 5, bundledPhotoName: "DemoSedan",
                       isDemo: true, confidence: 0.78)
    ]

    // MARK: - Leaderboard (seeded Top 50 until a backend exists)

    var leaderboard: [LeaderboardEntry] {
        var entries = Self.seededDrivers
        if let profile {
            entries.append(LeaderboardEntry(alias: profile.alias,
                                            valueUSD: garageTotalUSD,
                                            isYou: true, garage: garage))
        }
        return entries.sorted { $0.valueUSD > $1.valueUSD }
    }

    /// Rank with ties sharing a rank. Nil when unranked ($0 garage).
    func rank(of entry: LeaderboardEntry, in board: [LeaderboardEntry]) -> Int? {
        guard entry.valueUSD > 0 else { return nil }
        return board.filter { $0.valueUSD > entry.valueUSD }.count + 1
    }

    var myRank: Int? {
        guard let me = leaderboard.first(where: { $0.isYou }) else { return nil }
        return rank(of: me, in: leaderboard)
    }

    static let seededDrivers: [LeaderboardEntry] = {
        // Deterministic rivals: Driver- + 9 hex chars, descending values
        // from about $31.4M down to about $52k.
        var rng = SeededRNG(seed: 0xC0FFEE)
        let hex = Array("0123456789abcdef")
        var entries: [LeaderboardEntry] = []
        var previous = Int.max
        for i in 0..<50 {
            let alias = "Driver-" + String((0..<9).map { _ in hex[Int(rng.next() % 16)] })
            let fraction = Double(i) / 49.0
            let curve = exp(log(31_400_000.0) + (log(52_000.0) - log(31_400_000.0)) * fraction)
            let jitter = 0.97 + Double(rng.next() % 4) / 100.0
            var value = Int(curve * jitter)
            if i == 0 { value = 31_400_000 }
            if i == 49 { value = 52_000 }
            value = min(value, previous - 1_000)
            previous = value
            entries.append(LeaderboardEntry(alias: alias, valueUSD: value,
                                            garage: seededGarage(seed: UInt64(i + 7), total: value)))
        }
        return entries
    }()

    private static func seededGarage(seed: UInt64, total: Int) -> [ScannedVehicle] {
        var rng = SeededRNG(seed: seed &* 2654435761)
        let pool = VehicleCatalog.all.filter { $0.valueUSD > 60_000 }
        guard !pool.isEmpty else { return [] }
        var vehicles: [ScannedVehicle] = []
        var remaining = total
        for _ in 0..<6 {
            let entry = pool[Int(rng.next() % UInt64(pool.count))]
            let vice = VehicleCatalog.vice(for: entry)
            let bonus = vice != nil ? entry.valueUSD / 4 : 0
            vehicles.append(ScannedVehicle(
                year: entry.midYear, make: entry.make, model: entry.model, trim: "",
                category: entry.category, colorName: "—", valueUSD: entry.valueUSD,
                viceBonusUSD: bonus, viceID: entry.viceID, viceName: entry.viceName,
                weightKg: entry.weightKg, powerHp: entry.powerHp, torqueNm: entry.torqueNm,
                zeroTo100: entry.zeroTo100, topSpeedKmh: entry.topSpeedKmh,
                seats: entry.seats, bundledPhotoName: "HeroSports"))
            remaining -= entry.valueUSD + bonus
            if remaining <= 0 { break }
        }
        return vehicles
    }

    /// Plain share text. There is no live referral program or
    /// referral domain yet, so nothing here promises credit.
    var shareText: String {
        "Scan cars, grow your garage, climb the leaderboard with Grand Vault. My garage is worth \(Theme.money(garageTotalUSD))."
    }
}

/// Small deterministic RNG so seeded rivals are stable between launches.
struct SeededRNG {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 1 : seed }
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}
