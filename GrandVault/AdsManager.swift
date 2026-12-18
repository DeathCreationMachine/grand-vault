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
    private var readinessTimer: Timer?
    private let defaults = UserDefaults.standard

    var adsEnabled: Bool { AppConfig.adsConfigured && !adsRemoved }

    /// ATT first, then initialize. Called once the app is active so
    /// the system prompt can actually appear.
    func start() {
        guard !isStarted, AppConfig.adsConfigured, !adsRemoved else { return }
        isStarted = true
        Task {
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
                self.bannerReady = self.adsEnabled && self.isInitialized
                    && Appodeal.isReadyForShow(with: .bannerBottom)
                #endif
            }
        }
    }

    private var rootViewController: UIViewController? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }?.rootViewController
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

/// Banner slot for the bottom of Garage / Leaderboard. Renders
/// nothing (zero height) until an ad is ready, and nothing at all
/// when ads are removed or not configured yet.
struct AdBannerSlot: View {
    @EnvironmentObject var ads: AdsManager

    var body: some View {
        if ads.adsEnabled && ads.bannerReady {
            BannerContainer()
                .frame(height: 50)
                .frame(maxWidth: .infinity)
                .background(Theme.barBg)
        }
    }
}

#if canImport(Appodeal)
private struct BannerContainer: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .clear
        if let banner = Appodeal.banner() {
            banner.removeFromSuperview()
            if let root = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .flatMap({ $0.windows })
                .first(where: { $0.isKeyWindow })?.rootViewController {
                banner.rootViewController = root
            }
            banner.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(banner)
            NSLayoutConstraint.activate([
                banner.centerXAnchor.constraint(equalTo: container.centerXAnchor),
                banner.topAnchor.constraint(equalTo: container.topAnchor),
                banner.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            ])
        }
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
#else
private struct BannerContainer: View {
    var body: some View { Color.clear }
}
#endif
