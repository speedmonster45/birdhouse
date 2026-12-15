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

private struct AuthResponse: Decodable {
    let status: String?
    let user: AuthUser?
    let token: String?
    let authenticated: Bool?
}

private struct AuthConfigResponse: Decodable {
    let enabled: Bool?
    let googleEnabled: Bool?
    let env: String?

    enum CodingKeys: String, CodingKey {
        case enabled, env
        case googleEnabled = "google_enabled"
    }
}

/// Cross-platform Account & Google SSO Manager (Email/Password + Google OAuth 2.0 via ASWebAuthenticationSession).
/// Shares accounts seamlessly between the Production Web app (`https://avianlens-prod.onrender.com`)
/// and this native iPhone app, while keeping physical feeder remote controls strictly LAN-only!
@MainActor
final class AuthManager: NSObject, ObservableObject {
    private static let tokenKeychainAccount = "avianlens_user_session_token_v1"
    private static let accountServerKey = "avianlens_account_server_url_v1"
    static let defaultProdAccountServer = "https://avianlens-prod.onrender.com"

    @Published var accountServerURL: String {
        didSet {
            let clean = accountServerURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            UserDefaults.standard.set(clean, forKey: Self.accountServerKey)
        }
    }
    @Published private(set) var currentUser: AuthUser?
    @Published private(set) var googleSSOAvailable: Bool = false
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?

    var isSignedIn: Bool { currentUser != nil }

    var sessionToken: String? {
        KeychainHelper.read(for: Self.tokenKeychainAccount)
    }

    private var webAuthSession: ASWebAuthenticationSession?

    override init() {
        let saved = UserDefaults.standard.string(forKey: Self.accountServerKey)
        self.accountServerURL = (saved?.isEmpty == false) ? saved! : Self.defaultProdAccountServer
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
        } catch {
            googleSSOAvailable = false
        }
    }

    func signUp(email: String, password: String, displayName: String) async -> Bool {
        await submitEmailAuth(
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
        await submitEmailAuth(
            endpoint: "api/v1/auth/login",
            body: [
                "email": email.trimmingCharacters(in: .whitespacesAndNewlines),
                "password": password,
                "device_label": "iphone_app"
            ]
        )
    }

    private func submitEmailAuth(endpoint: String, body: [String: String]) async -> Bool {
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
            return true
        } catch {
            errorMessage = "Could not reach account server: \(error.localizedDescription)"
            return false
        }
    }

    /// Launches official Google OAuth 2.0 SSO using Apple's native ASWebAuthenticationSession
    /// and receives the signed session token back via `avianlens://auth/callback?token=...`.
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
