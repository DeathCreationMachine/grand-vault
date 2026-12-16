import SwiftUI

/// Profile sheet: provider, alias, refer, share, Scanner AI, sign out.
struct ProfileSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State private var showReferral = false
    @State private var showAISettings = false
    @State private var legal: LegalDoc?

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    CloseButton { dismiss() }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)

                ScrollView {
                    VStack(spacing: 20) {
                        Image(systemName: store.profile?.provider == .apple
                              ? "apple.logo" : "person.crop.circle.fill")
                            .font(.system(size: 34, weight: .bold))
                            .foregroundStyle(Theme.mint)
                            .frame(width: 84, height: 84)
                            .background(Circle().fill(Theme.card))
                            .overlay(Circle().stroke(Theme.ringGradient, lineWidth: 3))
                            .shadow(color: Theme.cyan.opacity(0.35), radius: 12)

                        VStack(spacing: 4) {
                            Text(store.profile?.alias ?? "Driver")
                                .font(Theme.display(23, .heavy))
                                .foregroundStyle(Theme.textPrimary)
                            Text(store.profile?.provider.label ?? "")
                                .font(Theme.font(14))
                                .foregroundStyle(Theme.textSecondary)
                            Text("Garage value \(Theme.money(store.garageTotalUSD))")
                                .font(Theme.display(18, .heavy))
                                .foregroundStyle(Theme.mint)
                            if store.currentStreak > 0 {
                                Label("\(store.currentStreak)-day streak", systemImage: "flame.fill")
                                    .font(Theme.font(14, .bold))
                                    .foregroundStyle(Theme.flame)
                            }
                            if store.bountyCreditUSD > 0 {
                                Text("Includes +\(Theme.money(store.bountyCreditUSD)) bounty credit")
                                    .font(Theme.font(13, .bold))
                                    .foregroundStyle(Theme.gold)
                                    .padding(.top, 4)
                            }
                        }

                        PrimaryButton(title: "Refer", systemName: "person.badge.plus") {
                            withAnimation(Theme.easeOut(0.24)) { showReferral.toggle() }
                        }
                        if showReferral {
                            ReferralExpandView(link: store.referralLink)
                                .padding(16)
                                .cardSurface()
                        }

                        ShareLink(item: "Scan cars, grow your garage, climb the leaderboard with Grand Vault: \(store.referralLink)") {
                            HStack(spacing: 8) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(Theme.cyan)
                                Text("Share Grand Vault").font(Theme.font(16, .bold))
                            }
                            .foregroundStyle(Theme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .raisedSurface()
                        }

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
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .regular))
                                    .foregroundStyle(Theme.textMuted)
                            }
                            .padding(16)
                            .cardSurface()
                        }
                        .buttonStyle(PressButtonStyle())

                        HStack(spacing: 24) {
                            Button("Privacy policy") { legal = .privacy }
                            Button("Terms of service") { legal = .terms }
                        }
                        .font(Theme.font(13, .bold))
                        .foregroundStyle(Theme.cyan)
                        .padding(.top, 8)

                        Button("Sign out") {
                            store.signOut()
                            dismiss()
                        }
                        .font(Theme.font(15, .bold))
                        .foregroundStyle(Theme.danger)
                        .padding(.top, 12)
                    }
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.bottom, 32)
                }
            }
        }
        .sheet(isPresented: $showAISettings) {
            ScannerAISettingsSheet()
                .presentationDragIndicator(.hidden)
        }
        .sheet(item: $legal) { doc in
            LegalSheet(doc: doc)
        }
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
                            savedMessage = hasSavedKey ? "Saved. Your endpoint will be used for identification." : "Saved. Grand Vault AI will be used — add a key to use your own endpoint instead."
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
