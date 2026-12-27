import SwiftUI
#if canImport(GoogleSignIn)
import GoogleSignIn
#endif

enum AppTab: Hashable {
    case scanner, garage, leaderboard, settings
}

@main
struct GrandVaultApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var auth = AuthManager()
    @StateObject private var ads = AdsManager()
    @StateObject private var monetization = MonetizationManager()
    @ObservedObject private var language = LanguageStore.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: AppTab = .scanner
    @State private var syncTask: Task<Void, Never>?

    var body: some Scene {
        WindowGroup {
            Group {
                if store.profile != nil {
                    TabView(selection: $tab) {
                        ScanView(selectedTab: $tab)
                            .tabItem { Label(tr("Scanner"), systemImage: "viewfinder") }
                            .tag(AppTab.scanner)
                        GarageSheet(embedded: true, selectedTab: $tab)
                            .tabItem { Label(tr("Garage"), systemImage: "door.garage.closed") }
                            .tag(AppTab.garage)
                        LeaderboardSheet(embedded: true, selectedTab: $tab)
                            .tabItem { Label(tr("Leaderboard"), systemImage: "trophy.fill") }
                            .tag(AppTab.leaderboard)
                        SettingsView()
                            .tabItem { Label(tr("Settings"), systemImage: "gearshape.fill") }
                            .tag(AppTab.settings)
                    }
                    .tint(Theme.mint)
                } else {
                    LandingView()
                }
            }
            // Arabic iPhone (or manual override) = Arabic + RTL;
            // rebuilding on language change makes switching instant.
            .environment(\.layoutDirection, language.lang.layoutDirection)
            .id(language.lang)
            .environmentObject(store)
            .environmentObject(auth)
            .environmentObject(ads)
            .environmentObject(monetization)
            .preferredColorScheme(.dark)
            .onOpenURL { url in
                #if canImport(GoogleSignIn)
                _ = GIDSignIn.sharedInstance.handle(url)
                #endif
            }
            .onAppear { wireSync() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    ads.adsRemoved = monetization.adsRemoved
                    ads.start()
                }
            }
            .onChange(of: monetization.adsRemoved) { _, removed in
                ads.adsRemoved = removed
            }
            .onChange(of: auth.user) { _, user in
                if user != nil { Task { await syncGarage() } }
            }
        }
    }

    /// Sign-in carries the local alias; garage changes upload a
    /// backup (debounced) while signed in.
    private func wireSync() {
        auth.aliasProvider = { [weak store] in store?.profile?.alias }
        store.onGarageChanged = { [weak auth, weak store] in
            guard let auth, let store, auth.isSignedIn else { return }
            syncTask?.cancel()
            syncTask = Task {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard !Task.isCancelled else { return }
                await auth.uploadGarage(store.snapshot())
            }
        }
    }

    /// On sign-in: merge any server backup into local state, then
    /// upload the merged result so both sides agree.
    private func syncGarage() async {
        if let remote = await auth.downloadGarage() {
            store.mergeSnapshot(remote)
        }
        await auth.uploadGarage(store.snapshot())
    }
}
