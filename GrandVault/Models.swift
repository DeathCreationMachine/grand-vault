import Foundation

enum SignInProvider: String, Codable {
    case apple, guest
    var label: String { self == .apple ? "Apple sign-in linked" : "Guest driver" }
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

/// One scanned vehicle in the garage. Score is garage dollar value only.
struct ScannedVehicle: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var year: Int
    var make: String
    var model: String
    var trim: String
    var category: String
    var colorName: String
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

    var title: String {
        // Offline body-style estimates have no make and no known year;
        // the model field already reads e.g. "Sedan (estimate)".
        if make.isEmpty { return model }
        if model.isEmpty { return "\(year) \(make)" }
        return "\(year) \(make) \(model)"
    }
    var totalValueUSD: Int { valueUSD + viceBonusUSD }
    var isVice: Bool { viceID != nil }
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

struct LeaderboardEntry: Identifiable {
    var id: String { alias }
    var alias: String
    var valueUSD: Int
    var isYou: Bool = false
    var garage: [ScannedVehicle] = []
}
