import Foundation
import WatchConnectivity
import AVFoundation
import WatchKit
import WidgetKit

/// Runs on Apple Watch (watchOS 10.0+ — compatible with Series 4 through Ultra!).
/// Handles wrist bird-song recording, live acoustic level metering, WatchConnectivity sync,
/// and instant complication refreshes.
@MainActor
final class WatchSessionManager: NSObject, ObservableObject {
    static let shared = WatchSessionManager()
    private static let cacheKey = "avianlens_watch_snapshot_v1"

    @Published var snapshot: WatchSyncSnapshot
    @Published var isRecording: Bool = false
    @Published var elapsedSeconds: Double = 0.0
    @Published var levelBars: [Double] = Array(repeating: 0.14, count: 14)
    @Published var peakDb: Double = -54.0
    @Published var statusBanner: String? = nil
    @Published var isPhoneReachable: Bool = false

    private var recorder: AVAudioRecorder?
    private var currentRecordingURL: URL?
    private var meterTimer: Timer?
    private var startDate: Date?

    private override init() {
        if let data = WatchSharedStorage.defaults.data(forKey: WatchSharedStorage.snapshotKey),
           let decoded = try? JSONDecoder().decode(WatchSyncSnapshot.self, from: data) {
            self.snapshot = decoded
        } else {
            self.snapshot = WatchSyncSnapshot()
        }
        super.init()
        activateSession()
    }

    func activateSession() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func setStyle(_ style: WatchStylePack) {
        snapshot.watchStyleRaw = style.rawValue
        persistSnapshot()
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(
                ["action": "set_watch_style", "style": style.rawValue],
                replyHandler: nil,
                errorHandler: nil
            )
        }
        WKInterfaceDevice.current().play(.click)
    }

    func toggleFavorite(sightingId: String) {
        if let idx = snapshot.recentSightings.firstIndex(where: { $0.id == sightingId }) {
            let cur = snapshot.recentSightings[idx]
            snapshot.recentSightings[idx] = WatchSightingItem(
                id: cur.id,
                species: cur.species,
                confidencePct: cur.confidencePct,
                timestamp: cur.timestamp,
                isAudio: cur.isAudio,
                favorite: !cur.favorite
            )
            persistSnapshot()
        }
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(
                ["action": "toggle_favorite", "sighting_id": sightingId],
                replyHandler: nil,
                errorHandler: nil
            )
        }
        WKInterfaceDevice.current().play(.success)
    }

    func triggerPhoneScannerRemotely() {
        guard WCSession.default.isReachable else {
            statusBanner = "Open iPhone app to connect"
            return
        }
        WCSession.default.sendMessage(["action": "start_iphone_scanner"], replyHandler: nil, errorHandler: nil)
        statusBanner = "Triggered iPhone Scanner!"
        WKInterfaceDevice.current().play(.start)
    }

    // MARK: - Wrist Bird Song Recording

    func toggleRecording() {
        if isRecording {
            stopRecordingAndSync()
        } else {
            startRecording()
        }
    }

    func startRecording() {
        guard !isRecording else { return }
        let session = AVAudioSession.sharedInstance()
        session.requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                guard granted else {
                    self.statusBanner = "Enable Microphone in Watch Settings"
                    return
                }
                self.beginWatchAudioCapture()
            }
        }
    }

    private func beginWatchAudioCapture() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [])
            try session.setActive(true)

            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("watch_bird_\(Int(Date().timeIntervalSince1970)).m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]
            let rec = try AVAudioRecorder(url: tempURL, settings: settings)
            rec.isMeteringEnabled = true
            rec.record()

            self.recorder = rec
            self.currentRecordingURL = tempURL
            self.startDate = Date()
            self.elapsedSeconds = 0
            self.isRecording = true
            self.statusBanner = "Listening for bird song..."
            WKInterfaceDevice.current().play(.start)

            meterTimer?.invalidate()
            meterTimer = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.sampleAudioMeter()
                }
            }
        } catch {
            statusBanner = "Mic error: \(error.localizedDescription)"
        }
    }

    private func sampleAudioMeter() {
        guard let rec = recorder, rec.isRecording else { return }
        rec.updateMeters()
        let power = Double(rec.averagePower(forChannel: 0)) // -160 .. 0 dB
        self.peakDb = max(-60, min(0, power))
        let normalized = max(0.08, min(1.0, (power + 54.0) / 48.0))
        var shifted = Array(levelBars.dropFirst())
        shifted.append(normalized)
        self.levelBars = shifted
        if let st = startDate {
            self.elapsedSeconds = Date().timeIntervalSince(st)
        }
    }

    func stopRecordingAndSync() {
        meterTimer?.invalidate()
        meterTimer = nil
        recorder?.stop()
        recorder = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false)

        guard let fileURL = currentRecordingURL else { return }
        let dur = max(1.0, elapsedSeconds)

        if WCSession.isSupported() && WCSession.default.activationState == .activated {
            WCSession.default.transferFile(fileURL, metadata: [
                "duration_sec": dur,
                "location_label": snapshot.locationLabel
            ])
            statusBanner = "Sent \(String(format: "%.1fs", dur)) clip to iPhone!"
            WKInterfaceDevice.current().play(.success)
        } else {
            statusBanner = "Clip saved (waiting for iPhone)"
        }
    }

    private func persistSnapshot() {
        if let data = try? JSONEncoder().encode(snapshot) {
            WatchSharedStorage.defaults.set(data, forKey: WatchSharedStorage.snapshotKey)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func applyIncomingPayload(_ payload: [String: Any]) {
        guard let data = payload["snapshot_json"] as? Data,
              let decoded = try? JSONDecoder().decode(WatchSyncSnapshot.self, from: data) else {
            return
        }
        self.snapshot = decoded
        persistSnapshot()
    }
}

extension WatchSessionManager: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        let reachable = session.isReachable
        let ctx = session.receivedApplicationContext
        Task { @MainActor in
            self.isPhoneReachable = reachable
            if !ctx.isEmpty {
                self.applyIncomingPayload(ctx)
            }
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in
            self.isPhoneReachable = reachable
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in
            self.applyIncomingPayload(applicationContext)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor in
            self.applyIncomingPayload(message)
        }
    }
}
