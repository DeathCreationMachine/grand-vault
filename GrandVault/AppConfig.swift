import Foundation

/// One place for every value that is filled in outside the code.
/// The app compiles and runs with the placeholders below; the
/// affected feature reports honestly that it is not set up yet
/// instead of failing silently.
enum AppConfig {
    /// Grand Vault backend (identification, World First, accounts, sync).
    static let apiBaseURL = "https://grand-vault-api.abdulrahman-apps.workers.dev"

    // Google iOS OAuth client for bundle com.abdulrahman.grandvault.
    // The reversed client ID is in Info.plist (CFBundleURLTypes);
    // the same ID must be set as the backend GOOGLE_CLIENT_IDS var.
    static let googleIOSClientID = "599140635102-1hcrnv01vf7p9rn74jlpgl4ptithbrsu.apps.googleusercontent.com"

    // Appodeal app key for the Grand Vault iOS app. Public app
    // identifier; it ships in the binary.
    static let appodealAppKey = "5e62f267d55ff3b60e07112622887e5a31df784e3f6f741b"

    /// One-time Remove Ads purchase. Create this exact product ID in
    /// App Store Connect as a non-consumable.
    static let removeAdsProductID = "com.abdulrahman.grandvault.removeads"
    static let removeAdsFallbackPrice = "$2.99"

    /// Grand Vault Pro subscription (paywall shape only until these
    /// exact products exist in App Store Connect — the paywall
    /// shows "Coming soon" and cannot sell while StoreKit returns
    /// no product for them).
    static let proMonthlyProductID = "com.abdulrahman.grandvault.pro.monthly"
    static let proYearlyProductID = "com.abdulrahman.grandvault.pro.yearly"
    static let proMonthlyFallbackPrice = "$2.99"
    static let proYearlyFallbackPrice = "$19.99"

    static var googleConfigured: Bool { !googleIOSClientID.hasPrefix("TODO") }
    static var adsConfigured: Bool { !appodealAppKey.hasPrefix("TODO") }
}
