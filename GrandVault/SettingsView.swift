import SwiftUI
import AuthenticationServices

/// Settings tab: driver profile, account (Apple / Google / email),
/// Remove Ads, Scanner AI, preferences, privacy and data controls.
/// Scanning as a guest always works; an account only backs up and
/// restores the garage.
struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var auth: AuthManager
    @EnvironmentObject var monetization: MonetizationManager
    @State private var showAISettings = false
    @State private var legal: LegalDoc?
    @State private var confirmDeleteAccount = false
    @State private var confirmWipe = false
    @State private var editingAlias = false
    @State private var aliasDraft = ""
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true
    @AppStorage("bountyReminderEnabled") private var bountyReminderEnabled = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Settings")
                        .font(Theme.display(28, .heavy))
                        .tracking(-0.5)
                        .foregroundStyle(Theme.textPrimary)

                    profileCard
                    AccountSection()
                    removeAdsCard
                    scannerAICard
                    preferencesCard
                    aboutCard
                    dangerCard
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 16)
                .padding(.bottom, Theme.tabClearance + 16)
            }
        }
        .sheet(isPresented: $showAISettings) {
            ScannerAISettingsSheet()
                .presentationDragIndicator(.hidden)
        }
        .sheet(item: $legal) { doc in LegalSheet(doc: doc) }
        .confirmationDialog("Delete your account?",
                            isPresented: $confirmDeleteAccount,
                            titleVisibility: .visible) {
            Button("Delete account", role: .destructive) {
                Task { _ = await auth.deleteAccount() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes your account, its sign-ins and your garage backup from the server. This cannot be undone. Your garage on this iPhone stays unless you delete local data below.")
        }
        .confirmationDialog("Delete local data?",
                            isPresented: $confirmWipe,
                            titleVisibility: .visible) {
            Button("Delete local data", role: .destructive) { store.wipeLocalData() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes your garage, scan photos, alias, streak and Scanner AI key from this iPhone. If you are signed in, your server backup is not deleted by this.")
        }
    }

    // MARK: Profile

    private var profileCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(Theme.mint)
                    .frame(width: 56, height: 56)
                    .background(Circle().fill(Theme.raised))
                    .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.profile?.alias ?? "Driver")
                        .font(Theme.display(19, .heavy))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .allowsTightening(true)
                    Text(auth.user?.providerLabel
                         ?? store.profile?.provider.label ?? "Guest driver")
                        .font(Theme.font(13))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Button(editingAlias ? "Save" : "Edit") {
                    if editingAlias {
                        store.updateAlias(aliasDraft)
                        editingAlias = false
                    } else {
                        aliasDraft = store.profile?.alias ?? ""
                        editingAlias = true
                    }
                }
                .font(Theme.font(14, .bold))
                .foregroundStyle(Theme.cyan)
            }
            if editingAlias {
                TextField("Driver alias", text: $aliasDraft)
                    .autocorrectionDisabled()
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 12)
                    .frame(height: 48)
                    .background(RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.raised))
                    .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                        .stroke(Theme.hairline, lineWidth: 1))
            }
            HStack(spacing: 16) {
                stat(label: "Garage value", value: Theme.money(store.garageTotalUSD))
                stat(label: "Scans", value: "\(store.realScanCount)")
                stat(label: "Streak", value: "\(store.currentStreak)")
            }
            if store.bountyCreditUSD > 0 {
                Text("Includes +\(Theme.money(store.bountyCreditUSD)) bounty credit")
                    .font(Theme.font(13, .bold))
                    .foregroundStyle(Theme.gold)
            }
            ShareLink(item: store.shareText) {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.cyan)
                    Text("Share Grand Vault").font(Theme.font(15, .bold))
                }
                .foregroundStyle(Theme.textPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .raisedSurface()
            }
        }
        .padding(16)
        .cardSurface()
    }

    private func stat(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(Theme.display(17, .heavy))
                .foregroundStyle(Theme.mint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(Theme.font(12, .bold))
                .foregroundStyle(Theme.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Remove Ads

    private var removeAdsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Ads", icon: "rectangle.on.rectangle.slash", color: Theme.gold)
            if monetization.adsRemoved {
                Label("Ads removed. Thanks for supporting Grand Vault.",
                      systemImage: "checkmark.circle.fill")
                    .font(Theme.font(15, .bold))
                    .foregroundStyle(Theme.mint)
            } else {
                Text("Grand Vault is free with a small banner on Garage and Leaderboard and an occasional ad after scans. Remove them forever with one purchase — no subscription.")
                    .font(Theme.font(14))
                    .foregroundStyle(Theme.textSecondary)
                PrimaryButton(
                    title: monetization.isWorking
                        ? "Working…"
                        : "Remove Ads — \(monetization.priceText)") {
                    Task { await monetization.purchaseRemoveAds() }
                }
                .disabled(monetization.isWorking)
            }
            Button("Restore purchases") {
                Task { await monetization.restore() }
            }
            .font(Theme.font(14, .bold))
            .foregroundStyle(Theme.cyan)
            .disabled(monetization.isWorking)
            if let message = monetization.message {
                Text(message)
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(16)
        .cardSurface()
    }

    // MARK: Scanner AI / preferences / about / danger

    private var scannerAICard: some View {
        Button { showAISettings = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "key.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.gold)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Scanner AI")
                        .font(Theme.font(16, .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(KeychainStore.hasKey
                         ? "Your API key is saved. Your endpoint is used instead of Grand Vault AI"
                         : "Optional: use your own API key instead of Grand Vault AI")
                        .font(Theme.font(13))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textMuted)
            }
            .padding(16)
            .cardSurface()
        }
        .buttonStyle(PressButtonStyle())
    }

    private var preferencesCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Preferences", icon: "slider.horizontal.3", color: Theme.cyan)
            Toggle(isOn: $hapticsEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Haptics").font(Theme.font(15, .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("Ticks and thumps while scanning")
                        .font(Theme.font(13)).foregroundStyle(Theme.textSecondary)
                }
            }
            .tint(Theme.mint)
            Divider().background(Theme.hairline)
            Toggle(isOn: $bountyReminderEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daily Bounties reminder").font(Theme.font(15, .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("One evening reminder when new bounties are up")
                        .font(Theme.font(13)).foregroundStyle(Theme.textSecondary)
                }
            }
            .tint(Theme.mint)
            .onChange(of: bountyReminderEnabled) { _, enabled in
                BountyReminder.setEnabled(enabled)
            }
        }
        .padding(16)
        .cardSurface()
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("About", icon: "info.circle", color: Theme.cyan)
            HStack(spacing: 24) {
                Button("Privacy policy") { legal = .privacy }
                Button("Terms of service") { legal = .terms }
            }
            .font(Theme.font(14, .bold))
            .foregroundStyle(Theme.cyan)
            Text("Questions or problems? Email deathcreationmachine@gmail.com and mention Grand Vault.")
                .font(Theme.font(13))
                .foregroundStyle(Theme.textSecondary)
            Text("Version \(appVersion)")
                .font(Theme.font(13))
                .foregroundStyle(Theme.textMuted)
        }
        .padding(16)
        .cardSurface()
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    private var dangerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Your data", icon: "trash", color: Theme.danger)
            if auth.isSignedIn {
                Button("Delete account", role: .destructive) {
                    confirmDeleteAccount = true
                }
                .font(Theme.font(15, .bold))
                .foregroundStyle(Theme.danger)
                Divider().background(Theme.hairline)
            }
            Button("Delete local data", role: .destructive) {
                confirmWipe = true
            }
            .font(Theme.font(15, .bold))
            .foregroundStyle(Theme.danger)
        }
        .padding(16)
        .cardSurface()
    }

    func sectionTitle(_ title: String, icon: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(color)
            Text(title)
                .font(Theme.display(17, .heavy))
                .foregroundStyle(Theme.textPrimary)
        }
    }
}

/// Account card: sign in with Apple, Google, or email; sign out.
/// Guest play loses nothing — an account only backs up the garage.
struct AccountSection: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var auth: AuthManager
    @State private var email = ""
    @State private var password = ""
    @State private var creatingAccount = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "person.crop.circle")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.mint)
                Text("Account")
                    .font(Theme.display(17, .heavy))
                    .foregroundStyle(Theme.textPrimary)
            }

            if let user = auth.user {
                Text("Signed in as \(user.label)")
                    .font(Theme.font(15, .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("\(user.providerLabel). Your garage, alias, streak and bounty credit are backed up and restore on a new phone. Scan photos stay on this iPhone.")
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.textSecondary)
                Button("Sign out") { auth.signOut() }
                    .font(Theme.font(15, .bold))
                    .foregroundStyle(Theme.danger)
            } else {
                Text("You are playing as a guest. Scanning works fully without an account — sign in only to back up your garage and restore it on a new phone.")
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.textSecondary)

                SignInWithAppleButton(.continue) { request in
                    request.requestedScopes = [.fullName, .email]
                } onCompletion: { result in
                    auth.handleApple(result)
                }
                .signInWithAppleButtonStyle(.whiteOutline)
                .frame(height: 50)
                .clipShape(RoundedRectangle(cornerRadius: Theme.controlRadius))
                .disabled(auth.isWorking)

                Button { auth.signInWithGoogle() } label: {
                    HStack(spacing: 10) {
                        Text("G").font(Theme.display(17, .heavy))
                        Text("Continue with Google").font(Theme.font(15, .bold))
                    }
                    .foregroundStyle(Theme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .raisedSurface()
                }
                .buttonStyle(PressButtonStyle())
                .disabled(auth.isWorking)

                Divider().background(Theme.hairline)

                Text(creatingAccount ? "Create account with email" : "Sign in with email")
                    .font(Theme.font(15, .bold))
                    .foregroundStyle(Theme.textPrimary)
                TextField("Email", text: $email)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 12)
                    .frame(height: 50)
                    .background(RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.raised))
                    .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                        .stroke(Theme.hairline, lineWidth: 1))
                SecureField("Password", text: $password)
                    .textContentType(creatingAccount ? .newPassword : .password)
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 12)
                    .frame(height: 50)
                    .background(RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.raised))
                    .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                        .stroke(Theme.hairline, lineWidth: 1))
                PrimaryButton(title: auth.isWorking ? "Working…"
                              : (creatingAccount ? "Create account" : "Sign in")) {
                    Task {
                        if creatingAccount {
                            await auth.register(email: email, password: password)
                        } else {
                            await auth.login(email: email, password: password)
                        }
                        if auth.isSignedIn { password = "" }
                    }
                }
                .disabled(auth.isWorking || email.isEmpty || password.isEmpty)
                Button(creatingAccount ? "Already have an account? Sign in"
                                       : "New here? Create an account") {
                    creatingAccount.toggle()
                }
                .font(Theme.font(14, .bold))
                .foregroundStyle(Theme.cyan)
            }

            if let message = auth.message {
                Text(message)
                    .font(Theme.font(13, .bold))
                    .foregroundStyle(Theme.goldPale)
            }
        }
        .padding(16)
        .cardSurface()
    }
}

/// Bring-your-own-key Scanner AI configuration. Key → Keychain only.
struct ScannerAISettingsSheet: View {
    @Environment(\.dismiss) var dismiss
    @State private var settings = ScannerAISettings.load()
    @State private var apiKey = ""
    @State private var hasSavedKey = KeychainStore.hasKey
    @State private var savedMessage: String?

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                SheetHeader(title: "Scanner AI") { dismiss() }
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("By default, each scan photo is sent to Grand Vault AI to identify the vehicle; it is used for identification only and is not stored. If you add your own OpenAI-compatible API key, the photo goes to your endpoint instead. With no connection, the scanner falls back to an offline body-style estimate.")
                            .font(Theme.font(14))
                            .foregroundStyle(Theme.textSecondary)

                        fieldLabel("API key")
                        SecureField(hasSavedKey ? "Key saved in Keychain — paste to replace" : "sk-…",
                                    text: $apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .foregroundStyle(Theme.textPrimary)
                            .font(Theme.mono(14))
                            .padding(.horizontal, 12)
                            .frame(height: 52)
                            .background(RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.card))
                            .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                                .stroke(Theme.hairline, lineWidth: 1))

                        fieldLabel("Endpoint")
                        TextField("https://api.openai.com/v1/chat/completions", text: $settings.endpoint)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .foregroundStyle(Theme.textPrimary)
                            .font(Theme.mono(14))
                            .padding(.horizontal, 12)
                            .frame(height: 52)
                            .background(RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.card))
                            .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                                .stroke(Theme.hairline, lineWidth: 1))

                        fieldLabel("Model")
                        TextField("gpt-4o-mini", text: $settings.model)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .foregroundStyle(Theme.textPrimary)
                            .font(Theme.mono(14))
                            .padding(.horizontal, 12)
                            .frame(height: 52)
                            .background(RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.card))
                            .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                                .stroke(Theme.hairline, lineWidth: 1))

                        Text("Your key is stored only in this iPhone's Keychain. It is never included in the app or sent anywhere except the endpoint above. Usage is billed to your own account with that provider.")
                            .font(Theme.font(13))
                            .foregroundStyle(Theme.textSecondary)

                        PrimaryButton(title: "Save") {
                            settings.save()
                            let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmed.isEmpty {
                                KeychainStore.saveKey(trimmed)
                                apiKey = ""
                                hasSavedKey = true
                            }
                            savedMessage = hasSavedKey
                                ? "Saved. Your endpoint will be used for identification."
                                : "Saved. Grand Vault AI will be used — add a key to use your own endpoint instead."
                            Haptics.success()
                        }

                        if hasSavedKey {
                            Button("Remove saved key", role: .destructive) {
                                KeychainStore.deleteKey()
                                hasSavedKey = false
                                savedMessage = "Key removed. Identification is back to Grand Vault AI."
                            }
                            .font(Theme.font(15))
                            .foregroundStyle(Theme.danger)
                            .frame(maxWidth: .infinity)
                        }

                        if let savedMessage {
                            Text(savedMessage)
                                .font(Theme.font(13))
                                .foregroundStyle(Theme.success)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 32)
                }
            }
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(Theme.font(13, .bold))
            .foregroundStyle(Theme.cyan)
    }
}
