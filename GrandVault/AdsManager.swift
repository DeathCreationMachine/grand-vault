import AppTrackingTransparency
import Foundation
import SwiftUI
import UIKit

#if canImport(Appodeal)
import Appodeal
#endif

/// Appodeal ads, kept off the scanner: a banner at the bottom of
/// the Garage and Leaderboard tabs (above the tab bar, never over
/// the camera), and one interstitial after every third dismissed
/// scan result — never on the first scan. The one-time Remove Ads
/// purchase turns both off. No rewarded ads: nothing in a scanner
/// should be gated behind watching one.
///
/// With the placeholder app key (AppConfig) nothing initializes and
/// no tracking prompt is shown.
@MainActor
final class AdsManager: NSObject, ObservableObject {
    @Published private(set) var isInitialized = false
    @Published private(set) var bannerReady = false
    @Published var adsRemoved = false {
        didSet { if adsRemoved { bannerReady = false } }
    }

    private var isStarted = false
    private var bannerVisible = false
    private var readinessTimer: Timer?
    private let defaults = UserDefaults.standard

    var adsEnabled: Bool { AppConfig.adsConfigured && !adsRemoved }

    /// ATT first, then initialize. Called once the app is active so
    /// the system prompt can actually appear.
    func start() {
        guard !isStarted, AppConfig.adsConfigured, !adsRemoved else { return }
        isStarted = true
        Task {
            // Let first frame + camera settle before ATT/SDK init
            // compete for the main thread at launch.
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !adsRemoved else { return }
            _ = await ATTrackingManager.requestTrackingAuthorization()
            initializeSDK()
        }
    }

    private func initializeSDK() {
        #if canImport(Appodeal)
        Appodeal.setInitializationDelegate(self)
        // Test mode is deliberately NOT enabled: release/TestFlight
        // builds request real ads once the real app key is filled in.
        Appodeal.initialize(withApiKey: AppConfig.appodealAppKey,
                            types: [.banner, .interstitial])
        #else
        isInitialized = true
        #endif
        startReadinessPolling()
    }

    private func startReadinessPolling() {
        readinessTimer?.invalidate()
        var elapsed = 0
        readinessTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                elapsed += 3
                if !self.isInitialized && elapsed >= 12 { self.isInitialized = true }
                #if canImport(Appodeal)
                let ready = self.adsEnabled && self.isInitialized
                    && Appodeal.isReadyForShow(with: .bannerBottom)
                if ready != self.bannerReady { self.bannerReady = ready }
                #endif
                // Stop once usable (or after 60s): a forever timer
                // publishing changes re-renders observers endlessly.
                if (self.isInitialized && self.bannerReady) || elapsed >= 180 {
                    self.readinessTimer?.invalidate()
                    self.readinessTimer = nil
                }
            }
        }
    }

    private var rootViewController: UIViewController? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }?.rootViewController
    }

    // MARK: Banner (Garage / Leaderboard bottom; slot reserves 50pt)

    func showBannerIfNeeded() {
        // If the banner wasn't ready during the first polling window,
        // restart polling so a later fill still gets shown.
        if adsEnabled, isStarted, !bannerReady, readinessTimer == nil {
            startReadinessPolling()
        }
        guard adsEnabled, isInitialized, bannerReady, !bannerVisible,
              let root = rootViewController else { return }
        #if canImport(Appodeal)
        Appodeal.showAd(.bannerBottom, rootViewController: root)
        bannerVisible = true
        #endif
    }

    func hideBanner() {
        guard bannerVisible else { return }
        #if canImport(Appodeal)
        Appodeal.hideBanner()
        #endif
        bannerVisible = false
    }

    // MARK: Interstitial (after result dismissal, capped)

    /// Call when a scan result card is dismissed. Shows at most one
    /// interstitial per three dismissals, never before the third,
    /// and never more than once an hour.
    func resultDismissed() {
        guard adsEnabled, isInitialized else { return }
        let count = defaults.integer(forKey: "gv.ads.resultDismissals") + 1
        defaults.set(count, forKey: "gv.ads.resultDismissals")
        guard count >= 3, count % 3 == 0 else { return }
        let last = defaults.double(forKey: "gv.ads.lastInterstitial")
        let now = Date().timeIntervalSince1970
        guard now - last >= 3600 else { return }
        #if canImport(Appodeal)
        guard Appodeal.isReadyForShow(with: .interstitial),
              let root = rootViewController else { return }
        defaults.set(now, forKey: "gv.ads.lastInterstitial")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            Appodeal.showAd(.interstitial, rootViewController: root)
        }
        #endif
    }
}

#if canImport(Appodeal)
extension AdsManager: AppodealInitializationDelegate {
    nonisolated func appodealSDKDidInitialize() {
        Task { @MainActor in isInitialized = true }
    }
}
#endif

/// Banner slot for the bottom of Garage / Leaderboard. Reserves
/// 50pt only when ads are on; Appodeal draws the banner at the
/// bottom of the screen above the tab bar area.
struct AdBannerSlot: View {
    @EnvironmentObject var ads: AdsManager

    var body: some View {
        // Reserve space ONLY once a banner is actually ready.
        // Reserving 154pt unconditionally shrank every tab's
        // scroll viewport into a square above a black dead area.
        if ads.adsEnabled && ads.bannerReady {
            Color.clear
                .frame(height: 50)
                .frame(maxWidth: .infinity)
                .background(Theme.barBg)
                .onAppear { ads.showBannerIfNeeded() }
                .onChange(of: ads.bannerReady) { _, ready in
                    if ready { ads.showBannerIfNeeded() }
                }
                .onDisappear { ads.hideBanner() }
        }
    }
}
