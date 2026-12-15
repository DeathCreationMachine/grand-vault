import SwiftUI

@main
struct GrandVaultApp: App {
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            Group {
                if store.profile != nil {
                    ScanView()
                } else {
                    LandingView()
                }
            }
            .environmentObject(store)
            .preferredColorScheme(.dark)
        }
    }
}
