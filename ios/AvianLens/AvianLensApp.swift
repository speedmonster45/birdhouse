import SwiftUI
import UIKit
import CoreLocation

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
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var theme = ThemeManager()
    @StateObject private var networkGuard: LocalNetworkGuard
    @StateObject private var audioService: BirdAudioRecorderService
    @StateObject private var flags: FeatureFlagStore
    @StateObject private var auth: AuthManager
    @StateObject private var pushManager = PushNotificationManager.shared
    @StateObject private var watchBridge = PhoneWatchBridge.shared
    @StateObject private var store: AvianLensStore

    init() {
        // Tune shared URLCache for fast disk + memory image caching across Feed/Life List scrolls
        URLCache.shared = URLCache(
            memoryCapacity: 50 * 1024 * 1024,
            diskCapacity: 150 * 1024 * 1024,
            diskPath: "avianlens_image_cache"
        )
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
            rootWithObservers
        }
    }

    private var rootWithEnvironment: some View {
        RootTabView()
            .environmentObject(theme)
            .environmentObject(networkGuard)
            .environmentObject(audioService)
            .environmentObject(flags)
            .environmentObject(auth)
            .environmentObject(pushManager)
            .environmentObject(watchBridge)
            .environmentObject(store)
            .preferredColorScheme(theme.preferredColorScheme)
    }

    private var rootWithLifecycle: some View {
        rootWithEnvironment
            .onChange(of: scenePhase) { _, phase in
                store.setAppActive(phase == .active)
            }
            .onOpenURL { url in
                if url.scheme == "avianlens" && (url.host == "listen" || url.path.contains("listen")) {
                    openInstantAudioScanner(autoStart: true)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .avianLensOpenAudioScanner)) { note in
                let autoStart = (note.userInfo?["autostart"] as? Bool) ?? true
                openInstantAudioScanner(autoStart: autoStart)
            }
            .task {
                await bootstrapApp()
            }
    }

    private var rootWithObservers: some View {
        rootWithLifecycle
            .onChange(of: store.localFieldSightings.count) { _, _ in pushWatchSnapshot() }
            .onChange(of: store.remoteSightings.count) { _, _ in pushWatchSnapshot() }
            .onChange(of: store.cloudSyncedSightings.count) { _, _ in pushWatchSnapshot() }
            .onChange(of: store.showcaseActive) { _, _ in pushWatchSnapshot() }
            .onChange(of: flags.devBiomeThemes) { _, enabled in
                theme.biomeThemesFeatureEnabled = enabled
                if enabled && theme.selectedBiome == .auto {
                    refreshLocationBiomeIfAlreadyAuthorized()
                }
                pushWatchSnapshot()
            }
            .onChange(of: flags.variants) { _, _ in
                if flags.devWatchStyles {
                    let abStyle: WatchStylePack = flags.variant(for: "watch_default_style") == "B" ? .trailInstrument : .fieldCompass
                    theme.watchStyle = abStyle
                }
                pushWatchSnapshot()
            }
    }

    @MainActor
    private func bootstrapApp() async {
        store.attachThemeManager(theme)
        theme.biomeThemesFeatureEnabled = flags.devBiomeThemes
        if flags.devBiomeThemes && theme.selectedBiome == .auto {
            refreshLocationBiomeIfAlreadyAuthorized()
        }
        theme.onThemeChanged = { [weak store] in
            guard store != nil else { return }
            pushWatchSnapshot()
        }

        // Wire Apple Watch bidirectional companion bridge
        watchBridge.onWatchRequestedScanner = {
            openInstantAudioScanner(autoStart: true)
        }
        watchBridge.onReceivedWatchAudioClip = { fileURL, duration, locationLabel in
            audioService.importWatchRecording(fileURL: fileURL, durationSec: duration)
            store.is3DShowcaseOpen = false
            store.selectedTab = .listen
            store.showToast("⌚️ Song received from Apple Watch (\(locationLabel))!")
        }
        watchBridge.onWatchToggledFavorite = { sid in
            if let match = store.effectiveSightings.first(where: { $0.id == sid }) {
                Task {
                    await store.toggleFavorite(for: match)
                    pushWatchSnapshot()
                }
            }
        }
        watchBridge.onWatchChangedStyle = { newStyle in
            theme.watchStyle = newStyle
        }

        pushManager.onTokenUpdated = { _ in
            Task { await store.registerPushTokenEverywhere() }
        }
        auth.onSessionBecameActive = {
            Task {
                await store.syncCloudAccountState()
                await store.registerPushTokenEverywhere()
                pushWatchSnapshot()
            }
        }

        await pushManager.refreshAuthorizationStatus()
        await auth.refreshSession()
        await store.refreshAll(isInitial: true)
        pushWatchSnapshot()

        // Handle cold launch from Control Center / Lock Screen / Action Button / Siri!
        if AudioScannerLaunchCoordinator.shared.consumePendingAutoStart() {
            openInstantAudioScanner(autoStart: true)
        }
    }

    /// Refreshes GPS biome ONLY if the user has already granted Location authorization,
    /// avoiding an unprompted OS Location permission dialog on cold launch.
    private func refreshLocationBiomeIfAlreadyAuthorized() {
        let status = CLLocationManager().authorizationStatus
        guard status == .authorizedWhenInUse || status == .authorizedAlways else { return }
        theme.requestLocationBiomeRefresh()
    }

    private func openInstantAudioScanner(autoStart: Bool) {
        store.closeTourOnly()
        store.is3DShowcaseOpen = false
        store.selectedTab = .listen
        if autoStart && !audioService.isRecording {
            audioService.startRecording()
        }
    }

    private func pushWatchSnapshot() {
        // Count REAL (non-sample) sightings for the Watch Life List complication so it never shows
        // sample showcase birds as real discoveries!
        let realSightings = store.effectiveSightings.filter { !$0.isSample }
        let realSpecies = Set(realSightings.filter(\.isBird).map(\.displaySpecies))
        let recent = realSightings.prefix(8).map { s in
            WatchSightingItem(
                id: s.id,
                species: s.displaySpecies,
                confidencePct: s.confidencePercent,
                timestamp: s.timestamp,
                isAudio: s.mediaType == .audio,
                favorite: s.favorite
            )
        }
        let snap = WatchSyncSnapshot(
            speciesCount: realSpecies.count,
            verifiedVisits: realSightings.count,
            lastSpecies: realSightings.first?.displaySpecies ?? "Ready to Spot",
            lastUpdated: Date().timeIntervalSince1970,
            activeBiomeRaw: theme.effectiveBiome.rawValue,
            activeSeasonRaw: theme.effectiveSeason.rawValue,
            isNight: theme.isNightActive,
            watchStyleRaw: theme.watchStyle.rawValue,
            locationLabel: theme.detectedLocationLabel,
            recentSightings: recent
        )
        watchBridge.pushSnapshot(snap)
    }
}
