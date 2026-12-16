import Foundation
import UIKit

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

    private let profileKey = "driverProfile"
    private let garageKey = "garageVehicles"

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

    var garageTotalUSD: Int { garage.reduce(0) { $0 + $1.totalValueUSD } }
    var displayedTotalUSD: Int { displayedGarage.reduce(0) { $0 + $1.totalValueUSD } }

    var foundViceIDs: Set<String> {
        Set(displayedGarage.compactMap { $0.viceID })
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
        if showSampleGarage { showSampleGarage = false }
    }

    func replace(_ vehicle: ScannedVehicle) {
        if let idx = garage.firstIndex(where: { $0.id == vehicle.id }) {
            garage[idx] = vehicle
        }
    }

    func delete(_ vehicle: ScannedVehicle) {
        garage.removeAll { $0.id == vehicle.id }
        if let name = vehicle.photoFileName {
            try? FileManager.default.removeItem(at: Self.photoURL(name))
        }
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
        guard let data = image.jpegData(compressionQuality: 0.8) else { return nil }
        do {
            try data.write(to: Self.photoURL(name), options: .atomic)
            return name
        } catch { return nil }
    }

    func photo(for vehicle: ScannedVehicle) -> UIImage? {
        if let name = vehicle.photoFileName,
           let image = UIImage(contentsOfFile: Self.photoURL(name).path) {
            return image
        }
        if let bundled = vehicle.bundledPhotoName {
            return UIImage(named: bundled)
        }
        return nil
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

    var referralLink: String {
        "https://grandvault.app/r/\(profile?.referralCode ?? "")"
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
