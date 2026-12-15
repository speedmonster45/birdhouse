import Foundation
import AppIntents

public extension Notification.Name {
    static let avianLensOpenAudioScanner = Notification.Name("com.nathangillespie.avianlens.openAudioScanner")
}

/// Bridges cold-start and warm-start triggers from Control Center, Lock Screen,
/// Action Button, Siri, and Apple Shortcuts directly into the Bird Song Catcher.
@MainActor
public final class AudioScannerLaunchCoordinator {
    public static let shared = AudioScannerLaunchCoordinator()
    public var pendingAutoStart: Bool = false

    private init() {}

    public func triggerScanner(autoStart: Bool = true) {
        pendingAutoStart = autoStart
        NotificationCenter.default.post(
            name: .avianLensOpenAudioScanner,
            object: nil,
            userInfo: ["autostart": autoStart]
        )
    }

    public func consumePendingAutoStart() -> Bool {
        let val = pendingAutoStart
        pendingAutoStart = false
        return val
    }
}

/// Integrated App Intent callable from iOS Control Center, Lock Screen,
/// Action Button, Siri, Spotlight, and Apple Shortcuts.
public struct OpenBirdSongScannerIntent: AppIntent {
    public static var title: LocalizedStringResource = "Catch Bird Song"
    public static var description = IntentDescription("Opens AvianLens S3 straight to the Bird Song Catcher and starts listening immediately.")
    public static var openAppWhenRun: Bool = true

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        AudioScannerLaunchCoordinator.shared.triggerScanner(autoStart: true)
        return .result()
    }
}

public struct AvianLensShortcuts: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenBirdSongScannerIntent(),
            phrases: [
                "Catch a bird song in \(.applicationName)",
                "Scan bird audio in \(.applicationName)",
                "Listen for birds with \(.applicationName)",
                "Open bird scanner in \(.applicationName)"
            ],
            shortTitle: "Catch Bird Song",
            systemImageName: "waveform.badge.mic"
        )
    }
}
