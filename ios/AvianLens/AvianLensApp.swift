import SwiftUI
import UIKit

final class AvianLensAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        Task { @MainActor in
            PushNotificationManager.shared.didReceiveAPNsDeviceToken(deviceToken)
        }
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        Task { @MainActor in
            PushNotificationManager.shared.didFailToRegisterForRemoteNotifications(error)
        }
    }
}

@main
struct AvianLensApp: App {
    @UIApplicationDelegateAdaptor(AvianLensAppDelegate.self) var appDelegate

    @StateObject private var theme = ThemeManager()
    @StateObject private var networkGuard: LocalNetworkGuard
    @StateObject private var audioService: BirdAudioRecorderService
    @StateObject private var flags: FeatureFlagStore
    @StateObject private var auth: AuthManager
    @StateObject private var pushManager = PushNotificationManager.shared
    @StateObject private var store: AvianLensStore

    init() {
        let guardObj = LocalNetworkGuard()
        let audioObj = BirdAudioRecorderService()
        let flagsObj = FeatureFlagStore()
        let authObj = AuthManager()
        _networkGuard = StateObject(wrappedValue: guardObj)
        _audioService = StateObject(wrappedValue: audioObj)
        _flags = StateObject(wrappedValue: flagsObj)
        _auth = StateObject(wrappedValue: authObj)
        _store = StateObject(wrappedValue: AvianLensStore(
            networkGuard: guardObj,
            audioService: audioObj,
            flags: flagsObj,
            auth: authObj
        ))
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(theme)
                .environmentObject(networkGuard)
                .environmentObject(audioService)
                .environmentObject(flags)
                .environmentObject(auth)
                .environmentObject(pushManager)
                .environmentObject(store)
                .preferredColorScheme(theme.preferredColorScheme)
                .task {
                    store.attachThemeManager(theme)
                    pushManager.onTokenUpdated = { _ in
                        Task { await store.registerPushTokenEverywhere() }
                    }
                    auth.onSessionBecameActive = {
                        Task {
                            await store.syncCloudAccountState()
                            await store.registerPushTokenEverywhere()
                        }
                    }
                    await pushManager.refreshAuthorizationStatus()
                    await auth.refreshSession()
                    await store.refreshAll(isInitial: true)
                }
        }
    }
}
