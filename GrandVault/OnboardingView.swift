import SwiftUI
import AuthenticationServices

/// Landing: the car photo carries the colour; headline sits on calm
/// space, left aligned, one primary and one quiet secondary action.
struct LandingView: View {
    @EnvironmentObject var store: AppStore
    @State private var showSignIn = false
    @State private var showHelp = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    LogoView()
                    Spacer()
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 16)

                // The moment: a real car at night, full width.
                Image("HeroSports")
                    .resizable()
                    .scaledToFill()
                    .frame(height: 352)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .padding(.top, 24)

                VStack(alignment: .leading, spacing: 12) {
                    Text("Scan a car. Know what it is, and what it is worth.")
                        .font(Theme.font(28, .medium))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Hold the scanner on a real vehicle. It lands in your garage, and your garage value ranks you against other drivers.")
                        .font(Theme.font(15))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 28)

                Spacer(minLength: 24)

                VStack(spacing: 12) {
                    PrimaryButton(title: "Sign in") { showSignIn = true }
                    Button("How it works") { showHelp = true }
                        .font(Theme.font(15))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(height: 44)
                        .buttonStyle(PressButtonStyle())
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.bottom, 24)
            }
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
                    .font(Theme.font(20, .medium))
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
                .font(Theme.font(13))
                .foregroundStyle(Theme.textMuted)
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
    • If you add a Scanner AI key, it is stored in the iOS Keychain on your device only. It is never written into the app, a backup file we control, or any server of ours.

    What is sent, and when
    • By default, the photo you scan is sent to Grand Vault AI (grand-vault-api.abdulrahman-apps.workers.dev), our identification service running a Workers AI vision model, so it can identify the vehicle. The photo is sent for identification only, is processed to produce the result, and is not stored on the server. No alias, account, or location is sent with it.
    • If you add your own Scanner AI key in Profile → Scanner AI, the photo is sent to the endpoint you configured instead of Grand Vault AI. That service's own privacy policy applies to that request. Remove the key at any time to go back to Grand Vault AI.
    • With no connection, identification falls back to an offline body-style estimate that runs entirely on your iPhone and sends nothing anywhere.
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

    Identification
    Scan photos are sent to Grand Vault AI for identification by default, as described in the privacy policy. If you add your own API key in Profile → Scanner AI, photos go to your endpoint instead and you are responsible for that account, its costs and its terms. Make and model names in the correction picker come from the free US NHTSA car database; it covers US-market vehicles broadly, not literally every car, and identification itself is done by a vision model, so results can be wrong.

    Availability
    Features such as the leaderboard and referrals may change or be unavailable. The app is provided as-is without warranties of any kind.

    Contact
    Questions can be sent through the support contact listed on the App Store page for Grand Vault.
    """
}
