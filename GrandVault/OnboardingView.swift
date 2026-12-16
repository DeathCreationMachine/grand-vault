import SwiftUI
import AuthenticationServices

/// Landing: full-bleed hero photo with the logo over it, heavy
/// headline, mint sign-in, bonus chips previewing the mechanics.
struct LandingView: View {
    @EnvironmentObject var store: AppStore
    @State private var showSignIn = false
    @State private var showHelp = false

    var body: some View {
        // No .ignoresSafeArea() on the GeometryReader (zeroes the
        // insets, logo lands on the status bar); offset instead.
        GeometryReader { geo in
            let fullHeight = geo.size.height + geo.safeAreaInsets.top
                + geo.safeAreaInsets.bottom
            ZStack(alignment: .top) {
                Theme.bg.ignoresSafeArea()
                VStack(spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        Image("HeroSports")
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: fullHeight * 0.52)
                            .clipped()
                        LinearGradient(
                            colors: [Color.black.opacity(0.55), .clear, Theme.bg],
                            startPoint: .top, endPoint: .bottom)
                        LogoView()
                            .padding(.horizontal, Theme.pagePadding)
                            .padding(.top, geo.safeAreaInsets.top + 14)
                    }
                    .frame(height: fullHeight * 0.52)

                    VStack(alignment: .leading, spacing: 14) {
                        Text("Scan a car. Know what it is, and what it is worth.")
                            .font(Theme.display(31, .heavy))
                            .tracking(-0.5)
                            .foregroundStyle(Theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Hold the scanner on a real vehicle. It lands in your garage with every bonus it earns, and your garage value ranks you against other drivers.")
                            .font(Theme.font(15))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            chip(icon: "trophy.fill", text: "World First +50%", color: Theme.gold)
                            chip(icon: "flame.fill", text: "Streaks", color: Theme.flame)
                        }
                        HStack(spacing: 8) {
                            chip(icon: "target", text: "Daily Bounties", color: Theme.cyan)
                            chip(icon: "gamecontroller.fill", text: "Vice bonus +25%", color: Theme.pink)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.top, 6)

                    Spacer(minLength: 18)

                    VStack(spacing: 10) {
                        PrimaryButton(title: "Sign in") { showSignIn = true }
                        Button("How it works") { showHelp = true }
                            .font(Theme.font(15, .bold))
                            .foregroundStyle(Theme.cyan)
                            .frame(height: 44)
                            .buttonStyle(PressButtonStyle())
                    }
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.bottom, max(geo.safeAreaInsets.bottom, 16))
                }
            }
            .frame(width: geo.size.width, height: fullHeight)
            .offset(y: -geo.safeAreaInsets.top)
        }
        .sheet(isPresented: $showSignIn) {
            SignInSheet()
                .environmentObject(store)
                .presentationDetents([.height(440)])
                .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showHelp) {
            HelpSheet()
                .presentationDragIndicator(.hidden)
        }
    }

    private func chip(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(color)
            Text(text)
                .font(Theme.font(13, .bold))
                .foregroundStyle(Theme.textPrimary)
        }
        .padding(.horizontal, 13)
        .frame(height: 36)
        .background(Capsule().fill(Theme.card))
        .overlay(Capsule().stroke(color.opacity(0.5), lineWidth: 1))
    }
}

/// Sign-in dialog: Continue with Apple / Continue as guest.
struct SignInSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State private var legal: LegalDoc?

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 16) {
                HStack {
                    LogoView(compact: true)
                    Spacer()
                    CloseButton { dismiss() }
                }
                Text("Sign in to open your garage")
                    .font(Theme.display(22, .heavy))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                SignInWithAppleButton(.continue) { request in
                    request.requestedScopes = []
                } onCompletion: { result in
                    switch result {
                    case .success(let auth):
                        let userID = (auth.credential as? ASAuthorizationAppleIDCredential)?.user
                        store.signIn(provider: .apple, appleUserID: userID)
                        dismiss()
                    case .failure:
                        break
                    }
                }
                .signInWithAppleButtonStyle(.whiteOutline)
                .frame(height: 52)
                .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius))

                SecondaryButton(title: "Continue as guest") {
                    store.signIn(provider: .guest)
                    dismiss()
                }

                Text("Use the same sign-in method to open your garage")
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)

                Spacer(minLength: 4)

                HStack(spacing: 24) {
                    Button("Privacy policy") { legal = .privacy }
                    Button("Terms of service") { legal = .terms }
                }
                .font(Theme.font(13, .bold))
                .foregroundStyle(Theme.cyan)
            }
            .padding(Theme.pagePadding)
        }
        .sheet(item: $legal) { doc in
            LegalSheet(doc: doc)
        }
    }
}

enum LegalDoc: String, Identifiable {
    case privacy, terms
    var id: String { rawValue }
    var title: String { self == .privacy ? "Privacy policy" : "Terms of service" }
}

struct LegalSheet: View {
    let doc: LegalDoc
    @Environment(\.dismiss) var dismiss

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                SheetHeader(title: doc.title) { dismiss() }
                ScrollView {
                    Text(doc == .privacy ? Self.privacyText : Self.termsText)
                        .font(Theme.font(14))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 32)
                }
            }
        }
    }

    static let privacyText = """
    Grand Vault is a street scanner for real vehicles. This policy explains what the app stores and what it sends.

    What stays on your iPhone
    • Your garage: the vehicles you scan, their estimated values and scan dates.
    • Your scan photos. They are stored privately in the app on your device.
    • Your driver alias (for example Driver-1a2b3c4d5) and referral code.
    • Your scan streak, Daily Bounties progress and bounty credit, and a random per-install device identifier used only for World First claims (below).
    • If you add a Scanner AI key, it is stored in the iOS Keychain on your device only. It is never written into the app, a backup file we control, or any server of ours.

    What is sent, and when
    • By default, the photo you scan is sent to Grand Vault AI (grand-vault-api.abdulrahman-apps.workers.dev), our identification service running a Workers AI vision model, so it can identify the vehicle. The photo is sent for identification only, is processed to produce the result, and is not stored on the server. No alias, account, or location is sent with it.
    • If you add your own Scanner AI key in Profile → Scanner AI, the photo is sent to the endpoint you configured instead of Grand Vault AI. That service's own privacy policy applies to that request. Remove the key at any time to go back to Grand Vault AI.
    • With no connection, identification falls back to an offline body-style estimate that runs entirely on your iPhone and sends nothing anywhere.
    • World First: after a real named vehicle is identified, the app sends its make and model plus the random per-install device identifier to Grand Vault AI (the /claim endpoint) to check whether that vehicle has been claimed before. No photo, alias or location is sent with the claim. Correcting a vehicle to a different make/model sends a new claim the same way.
    • The "Not this vehicle?" correction picker downloads make and model names from the free US NHTSA car database (vpic.nhtsa.dot.gov). No photo or personal data is sent there.
    • Sign in with Apple is handled by Apple. Grand Vault receives only an anonymous user identifier, not your name or email, unless you choose to share them with Apple.

    What we do not do
    • No advertising, no tracking, no selling of data.
    • No location is collected. Grand Vault does not ask for your location.
    • No account is required: you can continue as a guest.

    Deleting your data
    Delete any scan from its vehicle page, or delete the app to remove your garage, photos, alias and stored key from the device.

    Contact
    Questions about privacy can be sent through the support contact listed on the App Store page for Grand Vault.
    """

    static let termsText = """
    By using Grand Vault you agree to these terms.

    The scanner
    Grand Vault identifies real vehicles from your camera and estimates their value. Estimates are for entertainment and comparison only; they are not valuations, offers, or financial advice, and they may be wrong. Use the correction option when an identification is wrong.

    Fair play
    • Scan only real vehicles in public places. Photos of screens, prints, toys, scale models, drawings or video games do not count.
    • The same vehicle can be added once per 90 seconds.
    • Do not scan vehicles in a way that endangers you or others, trespasses, or breaks local law. Never use the scanner while driving.
    • Do not attempt to manipulate garage values or the leaderboard.

    Your garage and alias
    Your alias is generated for you. Use the same sign-in method to open your garage. Guest garages live on the device; deleting the app deletes the garage.

    Referrals
    Referral credit is added to both garages when a referred driver scans their first vehicle, where that feature is available. Credit has no cash value.

    Bonuses, streaks and bounties
    Garage values include bonus rows where earned: World First (+50% of base value when our service says a make/model was claimed for the first time), Vice bonus (+25%), rarity bonuses, streak bonuses for scanning on consecutive days, and Daily Bounty credit. These are game figures with no cash value; World First is decided by our service and may be unavailable when it cannot be reached, in which case no World First bonus is added.

    Identification
    Scan photos are sent to Grand Vault AI for identification by default, as described in the privacy policy. If you add your own API key in Profile → Scanner AI, photos go to your endpoint instead and you are responsible for that account, its costs and its terms. Make and model names in the correction picker come from the free US NHTSA car database; it covers US-market vehicles broadly, not literally every car, and identification itself is done by a vision model, so results can be wrong.

    Availability
    Features such as the leaderboard and referrals may change or be unavailable. The app is provided as-is without warranties of any kind.

    Contact
    Questions can be sent through the support contact listed on the App Store page for Grand Vault.
    """
}
