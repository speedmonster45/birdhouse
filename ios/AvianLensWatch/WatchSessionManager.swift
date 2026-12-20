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
    private static let pendingClipsKey = "avianlens_watch_pending_clips_v1"

    private struct PendingWatchClip: Codable, Equatable {
        let filename: String
        let durationSec: Double
        let locationLabel: String
    }

    private static var persistentClipsDirectory: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("WatchBirdClips", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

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
        AVAudioApplication.requestRecordPermission { [weak self] granted in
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

            let filename = "watch_bird_\(Int(Date().timeIntervalSince1970))_\(UUID().uuidString.prefix(6)).m4a"
            let clipURL = Self.persistentClipsDirectory.appendingPathComponent(filename)
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]
            let rec = try AVAudioRecorder(url: clipURL, settings: settings)
            rec.isMeteringEnabled = true
            rec.record()

            self.recorder = rec
            self.currentRecordingURL = clipURL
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
        currentRecordingURL = nil
        let dur = max(1.0, elapsedSeconds)
        let pending = PendingWatchClip(
            filename: fileURL.lastPathComponent,
            durationSec: dur,
            locationLabel: snapshot.locationLabel
        )

        if WCSession.isSupported() && WCSession.default.activationState == .activated {
            WCSession.default.transferFile(fileURL, metadata: [
                "duration_sec": dur,
                "location_label": snapshot.locationLabel
            ])
            statusBanner = "Sent \(String(format: "%.1fs", dur)) clip to iPhone!"
            WKInterfaceDevice.current().play(.success)
        } else {
            enqueuePendingClip(pending)
            statusBanner = "Clip saved (will sync when iPhone connects)"
        }
    }

    private func loadPendingClips() -> [PendingWatchClip] {
        guard let data = UserDefaults.standard.data(forKey: Self.pendingClipsKey),
              let decoded = try? JSONDecoder().decode([PendingWatchClip].self, from: data) else {
            return []
        }
        return decoded
    }

    private func savePendingClips(_ clips: [PendingWatchClip]) {
        if let data = try? JSONEncoder().encode(clips) {
            UserDefaults.standard.set(data, forKey: Self.pendingClipsKey)
        }
    }

    private func enqueuePendingClip(_ clip: PendingWatchClip) {
        var queue = loadPendingClips()
        if !queue.contains(where: { $0.filename == clip.filename }) {
            queue.append(clip)
            savePendingClips(queue)
        }
    }

    private func flushPendingClips() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        let session = WCSession.default
        let inFlightNames = Set(session.outstandingFileTransfers.map { $0.file.fileURL.lastPathComponent })
        let activeRecordingName = currentRecordingURL?.lastPathComponent

        var queued = loadPendingClips()
        // Also recover any persisted .m4a clips in Documents not yet queued or in flight
        if let diskFiles = try? FileManager.default.contentsOfDirectory(at: Self.persistentClipsDirectory, includingPropertiesForKeys: nil) {
            let knownNames = Set(queued.map(\.filename))
            for url in diskFiles where url.pathExtension.lowercased() == "m4a" {
                let name = url.lastPathComponent
                if name != activeRecordingName && !knownNames.contains(name) && !inFlightNames.contains(name) {
                    queued.append(PendingWatchClip(filename: name, durationSec: 3.0, locationLabel: snapshot.locationLabel))
                }
            }
        }

        var sentCount = 0
        for clip in queued {
            let url = Self.persistentClipsDirectory.appendingPathComponent(clip.filename)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            if inFlightNames.contains(clip.filename) {
                continue
            }
            session.transferFile(url, metadata: [
                "duration_sec": clip.durationSec,
                "location_label": clip.locationLabel
            ])
            sentCount += 1
        }
        savePendingClips([])
        if sentCount > 0 {
            statusBanner = "Synced \(sentCount) queued clip\(sentCount == 1 ? "" : "s") to iPhone!"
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
            if activationState == .activated {
                self.flushPendingClips()
            }
        }
    }

    nonisolated func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        let fileURL = fileTransfer.file.fileURL
        let filename = fileURL.lastPathComponent
        let duration = (fileTransfer.file.metadata?["duration_sec"] as? Double) ?? 3.0
        let location = (fileTransfer.file.metadata?["location_label"] as? String) ?? ""
        Task { @MainActor in
            if error == nil {
                try? FileManager.default.removeItem(at: fileURL)
                var queue = self.loadPendingClips()
                queue.removeAll { $0.filename == filename }
                self.savePendingClips(queue)
            } else if FileManager.default.fileExists(atPath: fileURL.path) {
                self.enqueuePendingClip(
                    PendingWatchClip(
                        filename: filename,
                        durationSec: duration,
                        locationLabel: location.isEmpty ? self.snapshot.locationLabel : location
                    )
                )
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
