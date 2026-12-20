import Foundation
import AuthenticationServices
import UIKit

struct AuthUser: Codable, Equatable {
    let id: String
    let email: String
    let displayName: String
    let avatarUrl: String
    let authProvider: String

    enum CodingKeys: String, CodingKey {
        case id, email
        case displayName = "display_name"
        case avatarUrl = "avatar_url"
        case authProvider = "auth_provider"
    }
}

struct UserPreferencesDTO: Codable {
    var themeMode: String
    var tourDone: Bool
    var showcaseEnabled: Bool
    var minConfidence: Double
    var countryIso3: String
    var admin1Region: String
    var pushEnabled: Bool
    var quietStartHour: Int
    var quietEndHour: Int

    enum CodingKeys: String, CodingKey {
        case themeMode = "theme_mode"
        case tourDone = "tour_done"
        case showcaseEnabled = "showcase_enabled"
        case minConfidence = "min_confidence"
        case countryIso3 = "country_iso3"
        case admin1Region = "admin1_region"
        case pushEnabled = "push_enabled"
        case quietStartHour = "quiet_start_hour"
        case quietEndHour = "quiet_end_hour"
    }
}

struct SyncedLifeListEntryDTO: Codable {
    let id: String
    let species: String
    let mediaType: String
    let confidence: Double
    let timestamp: TimeInterval
    let locationLabel: String
    let fieldNote: String
    let userNotes: String
    let imageUrl: String
    let audioUrl: String
    let audioDurationSec: Double
    let favorite: Bool
    let sourceDevice: String

    enum CodingKeys: String, CodingKey {
        case id, species, confidence, timestamp, favorite
        case mediaType = "media_type"
        case locationLabel = "location_label"
        case fieldNote = "field_note"
        case userNotes = "user_notes"
        case imageUrl = "image_url"
        case audioUrl = "audio_url"
        case audioDurationSec = "audio_duration_sec"
        case sourceDevice = "source_device"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        species = try c.decodeIfPresent(String.self, forKey: .species) ?? "Unknown Bird"
        mediaType = try c.decodeIfPresent(String.self, forKey: .mediaType) ?? "photo"
        confidence = try c.decodeIfPresent(Double.self, forKey: .confidence) ?? 0.90
        timestamp = try c.decodeIfPresent(TimeInterval.self, forKey: .timestamp) ?? Date().timeIntervalSince1970
        locationLabel = try c.decodeIfPresent(String.self, forKey: .locationLabel) ?? ""
        fieldNote = try c.decodeIfPresent(String.self, forKey: .fieldNote) ?? ""
        userNotes = try c.decodeIfPresent(String.self, forKey: .userNotes) ?? ""
        imageUrl = try c.decodeIfPresent(String.self, forKey: .imageUrl) ?? ""
        audioUrl = try c.decodeIfPresent(String.self, forKey: .audioUrl) ?? ""
        audioDurationSec = try c.decodeIfPresent(Double.self, forKey: .audioDurationSec) ?? 0
        if let f = try? c.decode(Bool.self, forKey: .favorite) {
            favorite = f
        } else {
            favorite = (try c.decodeIfPresent(Int.self, forKey: .favorite) ?? 0) != 0
        }
        sourceDevice = try c.decodeIfPresent(String.self, forKey: .sourceDevice) ?? "synced"
    }
}

private struct UserLifeListResponse: Decodable {
    let entries: [SyncedLifeListEntryDTO]
}

private struct AuthResponse: Decodable {
    let status: String?
    let user: AuthUser?
    let token: String?
    let authenticated: Bool?
}

private struct AuthConfigResponse: Decodable {
    let enabled: Bool?
    let googleEnabled: Bool?
    let appleEnabled: Bool?
    let apnsEnabled: Bool?
    let databaseEngine: String?
    let env: String?

    enum CodingKeys: String, CodingKey {
        case enabled, env
        case googleEnabled = "google_enabled"
        case appleEnabled = "apple_enabled"
        case apnsEnabled = "apns_enabled"
        case databaseEngine = "database_engine"
    }
}

/// Cross-platform Account, Sign in with Apple, Google SSO & Cloud Sync Manager.
/// Syncs identity, user preferences, and Life List across Web Prod and iPhone,
/// while keeping physical birdhouse remote controls strictly LAN-only.
@MainActor
final class AuthManager: NSObject, ObservableObject {
    private static let tokenKeychainAccount = "avianlens_user_session_token_v1"
    private static let accountServerKey = "avianlens_account_server_url_v1"
    static var defaultProdAccountServer: String { AppEnvironment.defaultCloudURL }
    private static let deprecatedCloudRunServer = "https://birdhouse-131582686701.us-central1.run.app"

    @Published var accountServerURL: String {
        didSet {
            let clean = accountServerURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            UserDefaults.standard.set(clean, forKey: Self.accountServerKey)
        }
    }
    @Published private(set) var currentUser: AuthUser?
    @Published private(set) var googleSSOAvailable: Bool = false
    @Published private(set) var appleSSOAvailable: Bool = true
    @Published private(set) var apnsConfiguredOnServer: Bool = false
    @Published private(set) var serverDatabaseEngine: String = "sqlite"
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?

    var onSessionBecameActive: (() -> Void)?

    var isSignedIn: Bool { currentUser != nil }

    var sessionToken: String? {
        KeychainHelper.read(for: Self.tokenKeychainAccount)
    }

    private var webAuthSession: ASWebAuthenticationSession?

    override init() {
        let saved = UserDefaults.standard.string(forKey: Self.accountServerKey)
        if let saved, !saved.isEmpty, saved != Self.deprecatedCloudRunServer {
            self.accountServerURL = saved
        } else {
            self.accountServerURL = Self.defaultProdAccountServer
            UserDefaults.standard.set(Self.defaultProdAccountServer, forKey: Self.accountServerKey)
        }
        super.init()
    }

    func refreshSession() async {
        errorMessage = nil
        await fetchAuthConfig()
        guard let token = sessionToken, !token.isEmpty,
              let url = URL(string: "\(accountServerURL)/api/v1/auth/me") else {
            currentUser = nil
            return
        }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                currentUser = nil
                return
            }
            let decoded = try JSONDecoder().decode(AuthResponse.self, from: data)
            currentUser = (decoded.authenticated == true) ? decoded.user : nil
            if currentUser != nil {
                onSessionBecameActive?()
            }
        } catch {
            // Preserve token when offline
        }
    }

    func fetchAuthConfig() async {
        guard let url = URL(string: "\(accountServerURL)/api/v1/auth/config") else { return }
        do {
            let (data, resp) = try await URLSession.shared.data(from: url)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return }
            let cfg = try JSONDecoder().decode(AuthConfigResponse.self, from: data)
            googleSSOAvailable = cfg.googleEnabled ?? false
            appleSSOAvailable = cfg.appleEnabled ?? true
            apnsConfiguredOnServer = cfg.apnsEnabled ?? false
            serverDatabaseEngine = cfg.databaseEngine ?? "sqlite"
        } catch {
            googleSSOAvailable = false
        }
    }

    // MARK: - Email Auth

    func signUp(email: String, password: String, displayName: String) async -> Bool {
        await submitAuthPost(
            endpoint: "api/v1/auth/signup",
            body: [
                "email": email.trimmingCharacters(in: .whitespacesAndNewlines),
                "password": password,
                "display_name": displayName.trimmingCharacters(in: .whitespacesAndNewlines),
                "device_label": "iphone_app"
            ]
        )
    }

    func signIn(email: String, password: String) async -> Bool {
        await submitAuthPost(
            endpoint: "api/v1/auth/login",
            body: [
                "email": email.trimmingCharacters(in: .whitespacesAndNewlines),
                "password": password,
                "device_label": "iphone_app"
            ]
        )
    }

    // MARK: - Native Sign in with Apple

    func handleAppleSignIn(result: Result<ASAuthorization, Error>) async -> Bool {
        switch result {
        case .failure(let error):
            let nsErr = error as NSError
            if nsErr.code != ASAuthorizationError.canceled.rawValue {
                errorMessage = "Sign in with Apple failed: \(error.localizedDescription)"
            }
            return false
        case .success(let auth):
            guard let credential = auth.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let identityToken = String(data: tokenData, encoding: .utf8) else {
                errorMessage = "Apple did not return an identity token."
                return false
            }
            let formatter = PersonNameComponentsFormatter()
            let fullName = credential.fullName.map { formatter.string(from: $0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            let email = credential.email ?? ""
            return await submitAuthPost(
                endpoint: "api/v1/auth/apple",
                body: [
                    "identity_token": identityToken,
                    "full_name": fullName,
                    "email": email,
                    "device_label": "iphone_apple_sso"
                ]
            )
        }
    }

    private func submitAuthPost(endpoint: String, body: [String: String]) async -> Bool {
        guard let url = URL(string: "\(accountServerURL)/\(endpoint)") else {
            errorMessage = "Invalid Account Server URL."
            return false
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return false }
            if !(200..<300).contains(http.statusCode) {
                let detail = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["detail"] as? String
                errorMessage = detail ?? "Sign-in failed (HTTP \(http.statusCode))."
                return false
            }
            let decoded = try JSONDecoder().decode(AuthResponse.self, from: data)
            if let tok = decoded.token {
                KeychainHelper.save(tok, for: Self.tokenKeychainAccount)
            }
            currentUser = decoded.user
            if currentUser != nil {
                onSessionBecameActive?()
            }
            return true
        } catch {
            errorMessage = "Could not reach account server: \(error.localizedDescription)"
            return false
        }
    }

    // MARK: - Google OAuth 2.0 SSO

    func signInWithGoogle() {
        errorMessage = nil
        guard let startURL = URL(string: "\(accountServerURL)/api/v1/auth/google/start?platform=ios&redirect_scheme=avianlens") else {
            errorMessage = "Invalid Account Server URL."
            return
        }
        isLoading = true

        let session = ASWebAuthenticationSession(
            url: startURL,
            callbackURLScheme: "avianlens"
        ) { [weak self] callbackURL, error in
            Task { @MainActor in
                guard let self else { return }
                self.isLoading = false
                if let error {
                    let nsErr = error as NSError
                    if nsErr.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                        return
                    }
                    self.errorMessage = "Google Sign-In failed: \(error.localizedDescription)"
                    return
                }
                guard let callbackURL,
                      let comps = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
                      let token = comps.queryItems?.first(where: { $0.name == "token" })?.value,
                      !token.isEmpty else {
                    self.errorMessage = "Google Sign-In did not return a session token."
                    return
                }
                KeychainHelper.save(token, for: Self.tokenKeychainAccount)
                await self.refreshSession()
            }
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = false
        self.webAuthSession = session
        session.start()
    }

    func signOut() async {
        if let token = sessionToken, let url = URL(string: "\(accountServerURL)/api/v1/auth/logout") {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            _ = try? await URLSession.shared.data(for: req)
        }
        KeychainHelper.delete(for: Self.tokenKeychainAccount)
        currentUser = nil
    }

    // MARK: - Cross-Device User Preferences & Life List Cloud Sync

    func fetchUserPreferences() async -> UserPreferencesDTO? {
        guard let token = sessionToken, !token.isEmpty,
              let url = URL(string: "\(accountServerURL)/api/v1/user/preferences") else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return nil
        }
        return try? JSONDecoder().decode(UserPreferencesDTO.self, from: data)
    }

    func patchUserPreferences(_ patch: [String: Any]) async {
        guard let token = sessionToken, !token.isEmpty,
              let url = URL(string: "\(accountServerURL)/api/v1/user/preferences") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "PATCH"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.httpBody = try? JSONSerialization.data(withJSONObject: patch)
        _ = try? await URLSession.shared.data(for: req)
    }

    func fetchUserLifeList() async -> [SyncedLifeListEntryDTO] {
        guard let token = sessionToken, !token.isEmpty,
              let url = URL(string: "\(accountServerURL)/api/v1/user/life-list") else { return [] }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(UserLifeListResponse.self, from: data) else {
            return []
        }
        return decoded.entries
    }

    @discardableResult
    func upsertUserLifeListEntries(_ entries: [[String: Any]]) async -> Bool {
        guard !entries.isEmpty,
              let token = sessionToken, !token.isEmpty,
              let url = URL(string: "\(accountServerURL)/api/v1/user/life-list") else { return false }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["entries": entries])
        guard let (_, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return false
        }
        return true
    }

    @discardableResult
    func deleteUserLifeListEntry(id: String) async -> Bool {
        let encodedId = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        guard let token = sessionToken, !token.isEmpty,
              let url = URL(string: "\(accountServerURL)/api/v1/user/life-list/\(encodedId)") else { return false }
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (_, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return false
        }
        return true
    }

    /// GDPR Art. 20: Export signed-in user's synced account data, preferences, and Life List as JSON.
    func exportAccountDataJSON() async -> String? {
        guard let token = sessionToken, !token.isEmpty,
              let url = URL(string: "\(accountServerURL)/api/v1/user/export") else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    /// GDPR Art. 17 & Apple App Store Guideline 5.1.1(v): Permanently delete account & synced data.
    func deleteAccountPermanently() async -> Bool {
        errorMessage = nil
        guard let token = sessionToken, !token.isEmpty,
              let url = URL(string: "\(accountServerURL)/api/v1/user/account") else {
            errorMessage = "You must be signed in to delete your account."
            return false
        }
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse else {
            errorMessage = "Could not reach account server to delete account."
            return false
        }
        guard (200..<300).contains(http.statusCode) else {
            let detail = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["detail"] as? String
            errorMessage = detail ?? "Account deletion failed (HTTP \(http.statusCode))."
            return false
        }
        await signOut()
        return true
    }
}

extension AuthManager: ASWebAuthenticationPresentationContextProviding {
    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            for scene in UIApplication.shared.connectedScenes {
                if let ws = scene as? UIWindowScene,
                   let win = ws.windows.first(where: \.isKeyWindow) ?? ws.windows.first {
                    return win
                }
            }
            return ASPresentationAnchor()
        }
    }
}
