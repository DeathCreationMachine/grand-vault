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
    @ObservedObject private var language = LanguageStore.shared
    @AppStorage("hapticsEnabled") private var hapticsEnabled = true
    @AppStorage("bountyReminderEnabled") private var bountyReminderEnabled = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(tr("Settings"))
                        .font(Theme.display(28, .heavy))
                        .tracking(L10n.tracking(-0.5))
                        .foregroundStyle(Theme.textPrimary)

                    profileCard
                    AccountSection()
                    proCard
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
        .confirmationDialog(tr("Delete your account?"),
                            isPresented: $confirmDeleteAccount,
                            titleVisibility: .visible) {
            Button(tr("Delete account"), role: .destructive) {
                Task { _ = await auth.deleteAccount() }
            }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(tr("This removes your account, its sign-ins and your garage backup from the server. This cannot be undone. Your garage on this iPhone stays unless you delete local data below."))
        }
        .confirmationDialog(tr("Delete local data?"),
                            isPresented: $confirmWipe,
                            titleVisibility: .visible) {
            Button(tr("Delete local data"), role: .destructive) { store.wipeLocalData() }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(tr("This deletes your garage, scan photos, alias, streak and Scanner AI key from this iPhone. If you are signed in, your server backup is not deleted by this."))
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
                    Text(store.profile?.alias ?? tr("Driver"))
                        .font(Theme.display(19, .heavy))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .allowsTightening(true)
                    Text(auth.user?.providerLabel
                         ?? store.profile?.provider.label ?? tr("Guest driver"))
                        .font(Theme.font(13))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Button(editingAlias ? tr("Save") : tr("Edit")) {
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
                TextField(tr("Driver alias"), text: $aliasDraft)
                    .autocorrectionDisabled()
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 12)
                    .frame(height: 48)
                    .background(RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.raised))
                    .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                        .stroke(Theme.hairline, lineWidth: 1))
            }
            HStack(spacing: 16) {
                stat(label: tr("Garage value"), value: Theme.money(store.garageTotalUSD))
                stat(label: tr("Scans"), value: "\(store.realScanCount)")
                stat(label: tr("Streak"), value: "\(store.currentStreak)")
            }
            if store.bountyCreditUSD > 0 {
                Text(trf("Includes +%@ bounty credit", Theme.money(store.bountyCreditUSD)))
                    .font(Theme.font(13, .bold))
                    .foregroundStyle(Theme.gold)
            }
            ShareLink(item: store.shareText) {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.cyan)
                    Text(tr("Share Grand Vault")).font(Theme.font(15, .bold))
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

    // MARK: Grand Vault Pro (shape; sells only when ASC products exist)

    @State private var proYearlySelected = true

    private var proCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Grand Vault Pro", icon: "crown.fill", color: Theme.gold)
            if monetization.isPro {
                Label(tr("Pro is active. Ads are off — thanks for supporting Grand Vault."),
                      systemImage: "checkmark.circle.fill")
                    .font(Theme.font(15, .bold)).foregroundStyle(Theme.mint)
            } else {
                Text(tr("No ads, couch-challenge history and stats, and collection themes. Scanning stays free for everyone — Pro never sells garage value or scan power."))
                    .font(Theme.font(14)).foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    proPlan(title: tr("Monthly"), price: monetization.proMonthlyPriceText,
                            note: tr("per month"), selected: !proYearlySelected) {
                        proYearlySelected = false
                    }
                    proPlan(title: tr("Yearly"), price: monetization.proYearlyPriceText,
                            note: tr("per year · best value"), selected: proYearlySelected) {
                        proYearlySelected = true
                    }
                }
                PrimaryButton(
                    title: monetization.proAvailable
                        ? (monetization.isWorking ? tr("Working…") : tr("Start Grand Vault Pro"))
                        : tr("Coming soon — not for sale yet")) {
                    Task { await monetization.purchasePro(yearly: proYearlySelected) }
                }
                .disabled(!monetization.proAvailable || monetization.isWorking)
                .opacity(monetization.proAvailable ? 1 : 0.55)
                Text(tr("Cancel anytime in your Apple Account subscriptions. Remove Ads owners keep ads off forever either way."))
                    .font(Theme.font(12)).foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .cardSurface()
    }

    private func proPlan(title: String, price: String, note: String,
                         selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.font(13, .bold)).foregroundStyle(Theme.textSecondary)
                Text(price).font(Theme.display(22, .heavy)).foregroundStyle(Theme.textPrimary)
                Text(note).font(Theme.font(12, .bold)).foregroundStyle(Theme.gold)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.raised))
            .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                .stroke(selected ? Theme.gold : Theme.hairline, lineWidth: selected ? 1.8 : 1))
        }
        .buttonStyle(PressButtonStyle())
    }

    // MARK: Remove Ads

    private var removeAdsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle(tr("Ads"), icon: "rectangle.on.rectangle.slash", color: Theme.gold)
            if monetization.adsRemoved {
                Label(tr("Ads removed. Thanks for supporting Grand Vault."),
                      systemImage: "checkmark.circle.fill")
                    .font(Theme.font(15, .bold))
                    .foregroundStyle(Theme.mint)
            } else {
                Text(tr("Grand Vault is free with a small banner on Garage and Leaderboard and an occasional ad after scans. Remove them forever with one purchase."))
                    .font(Theme.font(14))
                    .foregroundStyle(Theme.textSecondary)
                PrimaryButton(
                    title: monetization.isWorking
                        ? tr("Working…")
                        : trf("Remove Ads — %@", monetization.priceText)) {
                    Task { await monetization.purchaseRemoveAds() }
                }
                .disabled(monetization.isWorking)
            }
            Button(tr("Restore purchases")) {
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
                    Text(tr("Scanner AI"))
                        .font(Theme.font(16, .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(KeychainStore.hasKey
                         ? tr("Your API key is saved. Your endpoint is used instead of Grand Vault AI")
                         : tr("Optional: use your own API key instead of Grand Vault AI"))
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
            sectionTitle(tr("Preferences"), icon: "slider.horizontal.3", color: Theme.cyan)
            VStack(alignment: .leading, spacing: 8) {
                Text(tr("Language")).font(Theme.font(15, .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text(tr("Follows your iPhone language unless you choose one here."))
                    .font(Theme.font(13)).foregroundStyle(Theme.textSecondary)
                Picker(tr("Language"), selection: $language.pref) {
                    Text(tr("System")).tag(LanguagePref.system)
                    Text(tr("Arabic")).tag(LanguagePref.arabic)
                    Text(tr("English")).tag(LanguagePref.english)
                }
                .pickerStyle(.segmented)
            }
            Divider().background(Theme.hairline)
            Toggle(isOn: $hapticsEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Haptics")).font(Theme.font(15, .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(tr("Ticks and thumps while scanning"))
                        .font(Theme.font(13)).foregroundStyle(Theme.textSecondary)
                }
            }
            .tint(Theme.mint)
            Divider().background(Theme.hairline)
            Toggle(isOn: $bountyReminderEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Daily Bounties reminder")).font(Theme.font(15, .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(tr("One evening reminder when new bounties are up"))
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
            sectionTitle(tr("About"), icon: "info.circle", color: Theme.cyan)
            HStack(spacing: 24) {
                Button(tr("Privacy policy")) { legal = .privacy }
                Button(tr("Terms of service")) { legal = .terms }
            }
            .font(Theme.font(14, .bold))
            .foregroundStyle(Theme.cyan)
            Text(tr("Questions or problems? Email squidsaifsupport@gmail.com and mention Grand Vault."))
                .font(Theme.font(13))
                .foregroundStyle(Theme.textSecondary)
            Text(trf("Version %@", appVersion))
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
            sectionTitle(tr("Your data"), icon: "trash", color: Theme.danger)
            if auth.isSignedIn {
                Button(tr("Delete account"), role: .destructive) {
                    confirmDeleteAccount = true
                }
                .font(Theme.font(15, .bold))
                .foregroundStyle(Theme.danger)
                Divider().background(Theme.hairline)
            }
            Button(tr("Delete local data"), role: .destructive) {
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
                Text(tr("Account"))
                    .font(Theme.display(17, .heavy))
                    .foregroundStyle(Theme.textPrimary)
            }

            if let user = auth.user {
                Text(trf("Signed in as %@", user.label))
                    .font(Theme.font(15, .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text(trf("%@. Your garage, alias, streak and bounty credit are backed up and restore on a new phone. Scan photos stay on this iPhone.", user.providerLabel))
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.textSecondary)
                Button(tr("Sign out")) { auth.signOut() }
                    .font(Theme.font(15, .bold))
                    .foregroundStyle(Theme.danger)
            } else {
                Text(tr("You are playing as a guest. Scanning works fully without an account — sign in only to back up your garage and restore it on a new phone."))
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
                        Text(tr("Continue with Google")).font(Theme.font(15, .bold))
                    }
                    .foregroundStyle(Theme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .raisedSurface()
                }
                .buttonStyle(PressButtonStyle())
                .disabled(auth.isWorking)

                Divider().background(Theme.hairline)

                Text(creatingAccount ? tr("Create account with email") : tr("Sign in with email"))
                    .font(Theme.font(15, .bold))
                    .foregroundStyle(Theme.textPrimary)
                TextField(tr("Email"), text: $email)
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
                SecureField(tr("Password"), text: $password)
                    .textContentType(creatingAccount ? .newPassword : .password)
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 12)
                    .frame(height: 50)
                    .background(RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.raised))
                    .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                        .stroke(Theme.hairline, lineWidth: 1))
                PrimaryButton(title: auth.isWorking ? tr("Working…")
                              : (creatingAccount ? tr("Create account") : tr("Sign in"))) {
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
                Button(creatingAccount ? tr("Already have an account? Sign in")
                                       : tr("New here? Create an account")) {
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
                SheetHeader(title: tr("Scanner AI")) { dismiss() }
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(tr("By default, each scan photo is sent to Grand Vault AI to identify the vehicle; it is used for identification only and is not stored. If you add your own OpenAI-compatible API key, the photo goes to your endpoint instead. With no connection, the scanner falls back to an offline body-style estimate."))
                            .font(Theme.font(14))
                            .foregroundStyle(Theme.textSecondary)

                        fieldLabel(tr("API key"))
                        SecureField(hasSavedKey ? tr("Key saved in Keychain — paste to replace") : "sk-…",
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

                        fieldLabel(tr("Endpoint"))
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

                        fieldLabel(tr("Model"))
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

                        Text(tr("Your key is stored only in this iPhone's Keychain. It is never included in the app or sent anywhere except the endpoint above. Usage is billed to your own account with that provider."))
                            .font(Theme.font(13))
                            .foregroundStyle(Theme.textSecondary)

                        PrimaryButton(title: tr("Save")) {
                            settings.save()
                            let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmed.isEmpty {
                                KeychainStore.saveKey(trimmed)
                                apiKey = ""
                                hasSavedKey = true
                            }
                            savedMessage = hasSavedKey
                                ? tr("Saved. Your endpoint will be used for identification.")
                                : tr("Saved. Grand Vault AI will be used — add a key to use your own endpoint instead.")
                            Haptics.success()
                        }

                        if hasSavedKey {
                            Button(tr("Remove saved key"), role: .destructive) {
                                KeychainStore.deleteKey()
                                hasSavedKey = false
                                savedMessage = tr("Key removed. Identification is back to Grand Vault AI.")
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
