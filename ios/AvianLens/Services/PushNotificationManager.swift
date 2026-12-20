import Foundation
import UserNotifications
import UIKit

@MainActor
final class PushNotificationManager: NSObject, ObservableObject {
    static let shared = PushNotificationManager()

    private static let enabledKey = "avianlens_push_enabled_v1"
    private static let quietStartKey = "avianlens_quiet_start_v1"
    private static let quietEndKey = "avianlens_quiet_end_v1"

    @Published var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published var apnsDeviceToken: String = ""
    @Published var lastRegistrationStatus: String = "Not registered yet"
    @Published var pushEnabled: Bool {
        didSet { UserDefaults.standard.set(pushEnabled, forKey: Self.enabledKey) }
    }
    @Published var quietStartHour: Int {
        didSet { UserDefaults.standard.set(quietStartHour, forKey: Self.quietStartKey) }
    }
    @Published var quietEndHour: Int {
        didSet { UserDefaults.standard.set(quietEndHour, forKey: Self.quietEndKey) }
    }

    var apnsEnvironment: String {
        #if DEBUG
        return "development"
        #else
        return "production"
        #endif
    }

    var onTokenUpdated: ((String) -> Void)?

    private override init() {
        let savedEnabled = UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool
        self.pushEnabled = savedEnabled ?? true
        let savedStart = UserDefaults.standard.object(forKey: Self.quietStartKey) as? Int
        self.quietStartHour = savedStart ?? 22
        let savedEnd = UserDefaults.standard.object(forKey: Self.quietEndKey) as? Int
        self.quietEndHour = savedEnd ?? 6
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func refreshAuthorizationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        self.authorizationStatus = settings.authorizationStatus
        if settings.authorizationStatus == .authorized && pushEnabled {
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    func requestPermissionAndRegister() async {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            await refreshAuthorizationStatus()
            if granted {
                pushEnabled = true
                UIApplication.shared.registerForRemoteNotifications()
                lastRegistrationStatus = "Authorized — awaiting APNs device token..."
            } else {
                pushEnabled = false
                lastRegistrationStatus = "Notifications denied in iOS Settings."
            }
        } catch {
            lastRegistrationStatus = "Permission error: \(error.localizedDescription)"
        }
    }

    func didReceiveAPNsDeviceToken(_ tokenData: Data) {
        let hex = tokenData.map { String(format: "%02x", $0) }.joined()
        self.apnsDeviceToken = hex
        self.lastRegistrationStatus = "APNs Token Ready (\(apnsEnvironment))"
        onTokenUpdated?(hex)
    }

    func didFailToRegisterForRemoteNotifications(_ error: Error) {
        self.lastRegistrationStatus = "APNs unavailable: \(error.localizedDescription)"
    }

    func registerTokenWithServer(baseURL: String, bearerToken: String?) async {
        guard !apnsDeviceToken.isEmpty,
              let url = URL(string: "\(baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")))/api/v1/push/register") else {
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let tok = bearerToken, !tok.isEmpty {
            req.setValue("Bearer \(tok)", forHTTPHeaderField: "Authorization")
        }
        let body: [String: Any] = [
            "token": apnsDeviceToken,
            "platform": "ios",
            "token_type": "apns",
            "apns_env": apnsEnvironment,
            "quiet_start_hour": quietStartHour,
            "quiet_end_hour": quietEndHour
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (_, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                lastRegistrationStatus = "Registered for APNs (\(apnsEnvironment))"
            }
        } catch {
            // Will retry on next refresh
        }
    }

    /// Fires an instant local preview bird notification + optional remote APNs test push!
    func sendTestBirdAlert(accountServerURL: String, bearerToken: String?) async -> String {
        if authorizationStatus == .notDetermined {
            await requestPermissionAndRegister()
        }

        // 1. Schedule instant 1-second local banner so user can verify alert + sound right away
        let content = UNMutableNotificationContent()
        content.title = "🐦 Bird Spotted: Northern Cardinal"
        content.body = "94% match • Cracking black-oil sunflower seeds on your ribbed perch!"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1.5, repeats: false)
        let req = UNNotificationRequest(identifier: "avianlens-test-\(UUID().uuidString)", content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(req)

        // 2. Also attempt live remote APNs test push via server if registered
        if !apnsDeviceToken.isEmpty,
           let url = URL(string: "\(accountServerURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")))/api/v1/push/test") {
            var httpReq = URLRequest(url: url)
            httpReq.httpMethod = "POST"
            httpReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if let tok = bearerToken, !tok.isEmpty {
                httpReq.setValue("Bearer \(tok)", forHTTPHeaderField: "Authorization")
            }
            httpReq.httpBody = try? JSONSerialization.data(withJSONObject: [
                "species": "Northern Cardinal",
                "confidence": 0.94,
                "field_note": "Live APNs push test from AvianLens S3!"
            ])
            if let (data, resp) = try? await URLSession.shared.data(for: httpReq),
               let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let sent = obj["sent"] as? Bool, sent {
                return "Live APNs push + local test alert sent!"
            }
        }
        return "Local test bird alert triggered! (Add APNS_KEY_ID / APNS_TEAM_ID / APNS_PRIVATE_KEY on Render for remote background pushes.)"
    }
}

extension PushNotificationManager: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let action = response.notification.request.content.userInfo["action"] as? String
        if action == "open_audio_scanner" {
            Task { @MainActor in
                AudioScannerLaunchCoordinator.shared.triggerScanner(autoStart: true)
                completionHandler()
            }
        } else {
            completionHandler()
        }
    }
}
