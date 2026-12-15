import Foundation
import WatchConnectivity
import AVFoundation

/// Bidirectional iPhone <-> Apple Watch bridge powered by WatchConnectivity.
/// Syncs Life List stats, recent sightings, Seasonal/Biome themes, and Watch styles to the wrist,
/// and receives wrist-recorded bird song .m4a files back on iPhone for instant ID & Life List saving.
@MainActor
final class PhoneWatchBridge: NSObject, ObservableObject {
    static let shared = PhoneWatchBridge()

    @Published private(set) var isPaired: Bool = false
    @Published private(set) var isWatchAppInstalled: Bool = false
    @Published private(set) var isReachable: Bool = false
    @Published private(set) var lastWatchSyncDate: Date?

    var onReceivedWatchAudioClip: ((URL, Double, String) -> Void)?
    var onWatchRequestedScanner: (() -> Void)?
    var onWatchToggledFavorite: ((String) -> Void)?
    var onWatchChangedStyle: ((WatchStylePack) -> Void)?

    private override init() {
        super.init()
        activateIfSupported()
    }

    func activateIfSupported() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func pushSnapshot(_ snapshot: WatchSyncSnapshot) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        guard let data = try? JSONEncoder().encode(snapshot) else { return }

        let context: [String: Any] = [
            "snapshot_json": data,
            "updated_at": snapshot.lastUpdated
        ]
        try? session.updateApplicationContext(context)
        if session.isReachable {
            session.sendMessage(context, replyHandler: nil, errorHandler: nil)
        }
        lastWatchSyncDate = Date()
    }
}

extension PhoneWatchBridge: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        let paired = session.isPaired
        let installed = session.isWatchAppInstalled
        let reachable = session.isReachable
        Task { @MainActor in
            self.isPaired = paired
            self.isWatchAppInstalled = installed
            self.isReachable = reachable
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in
            self.isReachable = reachable
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let action = message["action"] as? String else { return }
        Task { @MainActor in
            switch action {
            case "start_iphone_scanner":
                self.onWatchRequestedScanner?()
            case "toggle_favorite":
                if let sid = message["sighting_id"] as? String {
                    self.onWatchToggledFavorite?(sid)
                }
            case "set_watch_style":
                if let raw = message["style"] as? String, let style = WatchStylePack(rawValue: raw) {
                    self.onWatchChangedStyle?(style)
                }
            default:
                break
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        let duration = (file.metadata?["duration_sec"] as? Double) ?? 5.0
        let locationLabel = (file.metadata?["location_label"] as? String) ?? "Apple Watch Catch"

        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("BirdRecordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fname = "watch_\(UUID().uuidString.prefix(8)).m4a"
        let dest = dir.appendingPathComponent(fname)
        do {
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: file.fileURL, to: dest)
            Task { @MainActor in
                self.onReceivedWatchAudioClip?(dest, duration, locationLabel)
            }
        } catch {
            // Ignore transient copy errors
        }
    }
}
