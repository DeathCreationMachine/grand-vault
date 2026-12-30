import Foundation
import AuthenticationServices
import Security
#if canImport(GoogleSignIn)
import GoogleSignIn
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Optional accounts. Guest play is the default and stays fully
/// available — scanning never needs an account. Signing in backs up
/// your garage, alias, streak and bounty credit so they survive a
/// reinstall or a new phone, and restores them on a new device.
/// Adapted from the proven One Country Left account design.
struct AccountUser: Codable, Equatable {
    let id: String
    let email: String?
    let displayName: String?
    let providers: [String]
    let linkedDevices: Int
    let createdAt: String

    var label: String {
        if let displayName, !displayName.isEmpty { return displayName }
        if let email, !email.isEmpty { return email }
        return tr("Signed in")
    }
    var providerLabel: String {
        let names = providers.map { provider in
            switch provider {
            case "apple": return "Apple"
            case "google": return "Google"
            case "email": return tr("Email")
            default: return provider.capitalized
            }
        }
        return names.isEmpty ? tr("Signed in") : trf("Signed in with %@", names.joined(separator: ", "))
    }
}

private struct AuthResponse: Decodable {
    let ok: Bool
    let token: String?
    let user: AccountUser?
}

private struct AuthErrorBody: Decodable { let error: String? }

enum AuthError: LocalizedError {
    case server(String)
    case network
    case googleNotConfigured
    case cancelled

    var errorDescription: String? {
        switch self {
        case .server(let code):
            switch code {
            case "invalid_credentials": return tr("Email or password is incorrect.")
            case "email_already_registered": return tr("That email already has an account. Sign in instead.")
            case "invalid_email_or_password": return tr("Enter a valid email and a password of at least 8 characters.")
            case "rate_limited": return tr("Too many attempts. Wait a minute and try again.")
            case "google_not_configured": return tr("Google sign-in is not set up yet.")
            case "unauthorized": return tr("Your session expired. Sign in again.")
            default: return tr("Sign-in failed. Try again in a moment.")
            }
        case .network: return tr("Could not reach the server. Check your connection.")
        case .googleNotConfigured: return tr("Google sign-in is not set up yet.")
        case .cancelled: return nil
        }
    }
}

/// Session token in the Keychain. (Named AuthKeychain because
/// KeychainStore already holds the Scanner AI key.)
enum AuthKeychain {
    private static let service = "com.abdulrahman.grandvault.auth"
    private static let account = "session-token"

    static func save(_ token: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = Data(token.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func clear() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

@MainActor
final class AuthManager: ObservableObject {
    @Published private(set) var user: AccountUser?
    @Published private(set) var isWorking = false
    @Published var message: String?
    /// Set by the app so sign-in can carry the local driver alias.
    var aliasProvider: () -> String? = { nil }
    /// Called after a successful sign-in (garage sync hook).
    var onSignedIn: (() -> Void)?

    private(set) var sessionToken: String?
    private let session: URLSession
    var isSignedIn: Bool { user != nil }

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        session = URLSession(configuration: config)
        sessionToken = AuthKeychain.load()
        if sessionToken != nil { Task { await refreshMe() } }
    }

    // MARK: Sign-in methods

    func handleApple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            if let authError = error as? ASAuthorizationError,
               authError.code == .canceled { return }
            message = tr("Apple sign-in failed. Try again.")
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let identityToken = String(data: tokenData, encoding: .utf8)
            else {
                message = tr("Apple sign-in failed. Try again.")
                return
            }
            var body: [String: Any] = ["identityToken": identityToken,
                                       "device": DeviceIdentity.id]
            if let alias = aliasProvider() { body["displayName"] = alias }
            Task { await perform { try await self.post("/auth/apple", body: body) } }
        }
    }

    func signInWithGoogle() {
        guard AppConfig.googleConfigured else {
            message = AuthError.googleNotConfigured.errorDescription
            return
        }
        #if canImport(GoogleSignIn) && canImport(UIKit)
        guard let root = Self.rootViewController() else {
            message = tr("Google sign-in failed. Try again.")
            return
        }
        isWorking = true
        GIDSignIn.sharedInstance.configuration =
            GIDConfiguration(clientID: AppConfig.googleIOSClientID)
        GIDSignIn.sharedInstance.signIn(withPresenting: root) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                self.isWorking = false
                if let error {
                    if (error as NSError).code != GIDSignInError.canceled.rawValue {
                        self.message = tr("Google sign-in failed. Try again.")
                    }
                    return
                }
                guard let idToken = result?.user.idToken?.tokenString else {
                    self.message = tr("Google sign-in failed. Try again.")
                    return
                }
                var body: [String: Any] = ["idToken": idToken,
                                           "device": DeviceIdentity.id]
                if let alias = self.aliasProvider() { body["displayName"] = alias }
                await self.perform { try await self.post("/auth/google", body: body) }
            }
        }
        #else
        message = AuthError.googleNotConfigured.errorDescription
        #endif
    }

    func register(email: String, password: String) async {
        var body: [String: Any] = ["email": email, "password": password,
                                   "device": DeviceIdentity.id]
        if let alias = aliasProvider() { body["displayName"] = alias }
        await perform { try await post("/auth/email/register", body: body) }
    }

    func login(email: String, password: String) async {
        await perform {
            try await post("/auth/email/login", body: [
                "email": email, "password": password, "device": DeviceIdentity.id,
            ])
        }
    }

    func signOut() {
        let token = sessionToken
        clearLocalSession()
        #if canImport(GoogleSignIn)
        GIDSignIn.sharedInstance.signOut()
        #endif
        if let token {
            Task { _ = try? await request("/auth/logout", method: "POST",
                                           body: [:], token: token) }
        }
    }

    /// Apple-required in-app account deletion: removes the account,
    /// its sign-ins and its garage backup on the server.
    func deleteAccount() async -> Bool {
        guard let token = sessionToken else { return false }
        isWorking = true
        defer { isWorking = false }
        do {
            _ = try await request("/auth/me", method: "DELETE", body: nil, token: token)
            clearLocalSession()
            #if canImport(GoogleSignIn)
            GIDSignIn.sharedInstance.signOut()
            #endif
            return true
        } catch let error as AuthError {
            message = error.errorDescription
            return false
        } catch {
            message = AuthError.network.errorDescription
            return false
        }
    }

    func refreshMe() async {
        guard let token = sessionToken else { return }
        do {
            let response = try await request("/auth/me", method: "GET",
                                             body: nil, token: token)
            user = response.user
        } catch AuthError.server(let code) where code == "unauthorized" {
            clearLocalSession()
        } catch {
            // Offline: stay signed in locally until reachable.
        }
    }

    // MARK: Garage backup / restore

    /// Upload the local garage snapshot. Fire-and-forget safe.
    func uploadGarage(_ snapshot: GarageSnapshot) async {
        guard let token = sessionToken else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let garageData = try? encoder.encode(snapshot),
              let garageObject = try? JSONSerialization.jsonObject(with: garageData)
        else { return }
        let body: [String: Any] = [
            "alias": snapshot.alias,
            "garage_value": snapshot.garageValueUSD,
            "scan_count": snapshot.vehicles.filter { !$0.isDemo }.count,
            "garage": garageObject,
        ]
        _ = try? await request("/sync/garage", method: "PUT", body: body, token: token)
    }

    /// Download the backed-up snapshot, nil when none/unreachable.
    func downloadGarage() async -> GarageSnapshot? {
        guard let token = sessionToken else { return nil }
        var urlRequest = URLRequest(
            url: URL(string: AppConfig.apiBaseURL + "/sync/garage")!)
        urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await session.data(for: urlRequest),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let garage = root["garage"]
        else { return nil }
        // The backend may return the snapshot object directly or as a
        // JSON string; accept both.
        let garageData: Data?
        if let string = garage as? String {
            garageData = string.data(using: .utf8)
        } else {
            garageData = try? JSONSerialization.data(withJSONObject: garage)
        }
        guard let garageData else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(GarageSnapshot.self, from: garageData)
    }

    // MARK: Plumbing

    private func clearLocalSession() {
        sessionToken = nil
        user = nil
        AuthKeychain.clear()
    }

    private func perform(_ action: () async throws -> AuthResponse) async {
        isWorking = true
        defer { isWorking = false }
        do {
            let response = try await action()
            if let token = response.token {
                sessionToken = token
                AuthKeychain.save(token)
            }
            user = response.user
            message = nil
            if user != nil { onSignedIn?() }
        } catch let error as AuthError {
            message = error.errorDescription
        } catch {
            message = AuthError.network.errorDescription
        }
    }

    private func post(_ path: String, body: [String: Any]) async throws -> AuthResponse {
        try await request(path, method: "POST", body: body, token: nil)
    }

    private func request(_ path: String, method: String,
                         body: [String: Any]?, token: String?) async throws -> AuthResponse {
        guard let url = URL(string: AppConfig.apiBaseURL + path) else {
            throw AuthError.network
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = method
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token {
            urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: urlRequest)
        } catch {
            throw AuthError.network
        }
        guard let http = response as? HTTPURLResponse else { throw AuthError.network }
        guard (200...299).contains(http.statusCode) else {
            let code = (try? JSONDecoder().decode(AuthErrorBody.self, from: data))?.error
            throw AuthError.server(code ?? "http_\(http.statusCode)")
        }
        if data.isEmpty { return AuthResponse(ok: true, token: nil, user: nil) }
        return try JSONDecoder().decode(AuthResponse.self, from: data)
    }

    #if canImport(UIKit)
    private static func rootViewController() -> UIViewController? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }?.rootViewController
    }
    #endif
}

/// Stable per-install id (same key AppStore.deviceID uses).
enum DeviceIdentity {
    static var id: String {
        if let existing = UserDefaults.standard.string(forKey: "deviceID") {
            return existing
        }
        let fresh = UUID().uuidString
        UserDefaults.standard.set(fresh, forKey: "deviceID")
        return fresh
    }
}

/// Everything needed to restore a garage on a new device. Scan
/// photos stay on the original device (photoFileName will not
/// resolve elsewhere and the card falls back to a silhouette);
/// values, bonuses, streak and bounty credit restore in full.
struct GarageSnapshot: Codable {
    var alias: String
    var referralCode: String
    var vehicles: [ScannedVehicle]
    var streakDays: Int
    var lastScanDayKey: String?
    var bountyCreditUSD: Int
    var creditedBountyKeys: [String]
    var garageValueUSD: Int
}
