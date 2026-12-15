import SwiftUI

@main
struct AvianLensApp: App {
    @StateObject private var theme = ThemeManager()
    @StateObject private var networkGuard: LocalNetworkGuard
    @StateObject private var audioService: BirdAudioRecorderService
    @StateObject private var flags: FeatureFlagStore
    @StateObject private var auth: AuthManager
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
                .environmentObject(store)
                .preferredColorScheme(theme.preferredColorScheme)
                .task {
                    await auth.refreshSession()
                    await store.refreshAll(isInitial: true)
                }
        }
    }
}
