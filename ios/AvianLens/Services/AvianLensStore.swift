import Foundation
import SwiftUI
import Combine

@MainActor
final class AvianLensStore: ObservableObject {
    private static let tourDoneKey = "avianlens_tour_done_v2"
    private static let showcaseKey = "avianlens_showcase_on_v2"
    private static let localSightingsFilename = "local_field_sightings.json"
    private static let audioPhotoAttachmentsKey = "avianlens_audio_photo_attachments_v1"
    private static let flagsSyncCooldownSec: TimeInterval = 300

    let networkGuard: LocalNetworkGuard
    let audioService: BirdAudioRecorderService
    let flags: FeatureFlagStore
    let auth: AuthManager
    private let api = AvianLensAPI()

    // Navigation & overlays
    @Published var selectedTab: AppTab = .feed
    @Published var is3DShowcaseOpen: Bool = false
    @Published var isWiFiSetupOpen: Bool = false
    @Published var isLiveFeedOpen: Bool = false
    @Published var focusedLiveFeederHost: String? = nil
    @Published var isPhoneCameraOpen: Bool = false
    @Published var isAccountSheetOpen: Bool = false
    @Published var isABLabOpen: Bool = false
    @Published var devUSBStatusText: String = "Check Dev Hub to detect ESP32-S3 over USB-C (even while iPhone is connected)."

    // Spotlight Guided Tour
    @Published var tourOpen: Bool = false
    @Published var tourStep: Int = 0
    @Published var showcaseActive: Bool = true

    // Sanctuary Data
    @Published var remoteSightings: [Sighting] = []
    @Published var cloudSyncedSightings: [Sighting] = []
    @Published var localFieldSightings: [Sighting] = []
    @Published var sampleSightings: [Sighting] = SampleData.makeSamples()

    private weak var themeManager: ThemeManager?

    func openLiveFeed(host: String? = nil) {
        focusedLiveFeederHost = host
        isLiveFeedOpen = true
    }

    func attachThemeManager(_ tm: ThemeManager) {
        self.themeManager = tm
    }
    @Published var analytics: AnalyticsSummary = AnalyticsSummary()
    @Published var feederStatus: FeederStatus = FeederStatus()
    @Published var hubConnected: Bool = false
    @Published var isRefreshing: Bool = false
    @Published var isCheckingOta: Bool = false
    @Published var lastRejected: RejectedPreview?
    @Published var toastMessage: String?
    @Published var alertTitle: String?
    @Published var alertMessage: String?

    // Editable settings mirrored to UI
    @Published var minConfidencePct: Double = 85
    @Published var countryIso3: String = "USA"
    @Published var admin1Region: String = "NC"
    @Published var cooldownSec: Int = 30

    private var pollTimer: AnyCancellable?
    private var hasInitializedShowcase = false
    private var isAppActive: Bool = true
    private var lastFlagsSyncDate: Date?
    private var audioPhotoAttachments: [String: String] = [:]

    init(
        networkGuard: LocalNetworkGuard,
        audioService: BirdAudioRecorderService,
        flags: FeatureFlagStore,
        auth: AuthManager
    ) {
        self.networkGuard = networkGuard
        self.audioService = audioService
        self.flags = flags
        self.auth = auth
        loadLocalFieldSightings()
        loadAudioPhotoAttachments()
        initShowcaseState(realCount: totalRealSightingsCount)

        // Periodic refresh every 12 seconds while active & able to reach paired Cloud (Wi-Fi or Cellular) or LAN hub
        pollTimer = Timer.publish(every: 12, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self,
                      self.isAppActive,
                      self.networkGuard.canSyncActiveFeeder else { return }
                Task { await self.refreshAll(isInitial: false) }
            }
    }

    func setAppActive(_ active: Bool) {
        let wasInactive = !isAppActive
        isAppActive = active
        if active && wasInactive {
            let needsFlagsSync = lastFlagsSyncDate.map { Date().timeIntervalSince($0) >= Self.flagsSyncCooldownSec } ?? true
            let canPollHub = networkGuard.canSyncActiveFeeder
            if canPollHub || needsFlagsSync {
                Task { await refreshAll(isInitial: false) }
            }
        }
    }

    // MARK: - Unified Effective Sightings & Life List

    var totalRealSightingsCount: Int {
        remoteSightings.count + localFieldSightings.count + cloudSyncedSightings.count
    }

    var effectiveSightings: [Sighting] {
        var combined: [Sighting] = []
        if showcaseActive {
            combined.append(contentsOf: sampleSightings)
        }
        // Merge local-only catches + remote hub sightings + cloud-synced user Life List (deduped by id)
        var seenIds = Set<String>()
        for s in (localFieldSightings + remoteSightings + cloudSyncedSightings).sorted(by: { $0.timestamp > $1.timestamp }) {
            if seenIds.insert(s.id).inserted {
                combined.append(s)
            }
        }
        return combined
    }

    var effectiveLifeList: [LifeListEntry] {
        var map: [String: (
            visits: Int, seen: Int, heard: Int,
            first: TimeInterval, last: TimeInterval,
            bestConf: Double, bestImg: String?,
            latestAudio: String?, latestLocalAudio: String?,
            favs: Int, isSample: Bool
        )] = [:]

        for s in effectiveSightings where s.isBird {
            let key = s.displaySpecies
            var cur = map[key] ?? (0, 0, 0, s.timestamp, s.timestamp, 0, nil, nil, nil, 0, s.isSample)
            cur.visits += 1
            if s.mediaType == .audio {
                cur.heard += 1
                if s.timestamp >= cur.last || cur.latestAudio == nil {
                    if !s.audioPath.isEmpty { cur.latestAudio = s.audioPath }
                    if let local = s.localAudioFilename { cur.latestLocalAudio = local }
                }
            } else {
                cur.seen += 1
                if s.classifierConfidence >= cur.bestConf || cur.bestImg == nil {
                    cur.bestImg = s.imagePath
                }
            }
            cur.first = min(cur.first, s.timestamp)
            cur.last = max(cur.last, s.timestamp)
            cur.bestConf = max(cur.bestConf, s.classifierConfidence)
            if s.favorite { cur.favs += 1 }
            if !s.isSample { cur.isSample = false }
            map[key] = cur
        }

        return map.map { species, v in
            LifeListEntry(
                species: species,
                visits: v.visits,
                seenCount: v.seen,
                heardCount: v.heard,
                firstSeen: v.first,
                lastSeen: v.last,
                bestConfidence: v.bestConf,
                bestImage: v.bestImg,
                latestAudioPath: v.latestAudio,
                latestLocalAudioFilename: v.latestLocalAudio,
                favorites: v.favs,
                isSample: v.isSample
            )
        }
        .sorted { lhs, rhs in
            if lhs.visits != rhs.visits { return lhs.visits > rhs.visits }
            return lhs.lastSeen > rhs.lastSeen
        }
    }

    var hourlyHistogram: [Int] {
        if showcaseActive && totalRealSightingsCount == 0 {
            return [0, 0, 0, 0, 0, 1, 3, 6, 5, 4, 2, 2, 1, 2, 3, 5, 4, 2, 1, 0, 0, 0, 0, 0]
        }
        var hours = analytics.hourlyHistogram.count == 24 ? analytics.hourlyHistogram : Array(repeating: 0, count: 24)
        for s in localFieldSightings where s.isBird {
            let hr = Calendar.current.component(.hour, from: Date(timeIntervalSince1970: s.timestamp))
            if (0..<24).contains(hr) { hours[hr] += 1 }
        }
        return hours
    }

    var totalNoiseFiltered: Int {
        analytics.rejectedCount + (showcaseActive ? 14 : 0)
    }

    var headerSubtitle: String {
        if !networkGuard.isConnected {
            return "Offline • Song Catching Active"
        }
        if !networkGuard.isOnWiFi {
            if networkGuard.activeUsesCloudHub {
                if hubConnected && feederStatus.lastSeen > 0 {
                    return "Cloud • \(feederStatus.shortPowerBadge) • v\(feederStatus.fwVersion)"
                }
                return "Cellular • Cloud Sync Ready"
            }
            return "Cellular • On-the-Go Birding"
        }
        if hubConnected && feederStatus.lastSeen > 0 {
            let stateText = feederStatus.online ? "Online" : "Sleep"
            return "\(stateText) • \(feederStatus.shortPowerBadge) • v\(feederStatus.fwVersion)"
        }
        if let active = networkGuard.activeFeeder {
            return "\(active.displayName) • Home Wi-Fi"
        }
        return "Backyard Sanctuary Ready"
    }

    // MARK: - Refresh & Sync

    func refreshAll(isInitial: Bool = false) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        let hubURL = networkGuard.activeHubURL
        let deviceId = networkGuard.activeDeviceId

        // Sync flags & experiments on initial launch or after >= 5-minute cooldown (never every 12s)
        let now = Date()
        let shouldSyncFlags = isInitial || lastFlagsSyncDate.map { now.timeIntervalSince($0) >= Self.flagsSyncCooldownSec } ?? true
        if shouldSyncFlags {
            lastFlagsSyncDate = now
            if !networkGuard.pairedFeeders.isEmpty,
               networkGuard.isOnWiFi,
               let validated = try? LocalNetworkGuard.validateLocalHubURL(hubURL) {
                await flags.syncFromServer(baseURL: validated.absoluteString)
            } else {
                await flags.syncFromServer(baseURL: auth.accountServerURL)
            }
        }

        // Do not poll local hub URLs when no feeder is paired
        guard !networkGuard.pairedFeeders.isEmpty else {
            hubConnected = false
            return
        }

        // Allow local LAN hub on Wi-Fi OR official AvianLens HTTPS Cloud (Render)
        guard let validated = try? LocalNetworkGuard.validateFeederHubURL(hubURL) else {
            hubConnected = false
            return
        }
        let isOfficialCloud = LocalNetworkGuard.isOfficialAvianLensCloudURL(validated.absoluteString)
        let isLoopback = validated.host == "localhost" || validated.host == "127.0.0.1"
        guard isOfficialCloud || networkGuard.isOnWiFi || isLoopback else {
            hubConnected = false
            return
        }

        do {
            async let sTask = api.fetchSightings(hubURL: validated.absoluteString)
            async let aTask = api.fetchAnalytics(hubURL: validated.absoluteString, deviceId: deviceId)
            async let fTask = api.fetchFeederStatus(hubURL: validated.absoluteString, deviceId: deviceId)

            let (sightings, an, status) = try await (sTask, aTask, fTask)
            let hadRealBefore = totalRealSightingsCount > 0

            self.remoteSightings = applyingLocalPhotoAttachments(sightings)
            self.analytics = an
            self.feederStatus = status
            self.hubConnected = true

            self.minConfidencePct = (status.minConfidence * 100.0).rounded()
            self.countryIso3 = status.countryIso3
            self.admin1Region = status.admin1Region
            self.cooldownSec = status.cooldownSec

            if isInitial && !hasInitializedShowcase {
                initShowcaseState(realCount: totalRealSightingsCount)
            } else if !hadRealBefore && totalRealSightingsCount > 0 {
                autoClearSamplesOnRealCapture()
            }

            // Sync any pending on-the-go bird song recordings to home hub automatically!
            await syncPendingLocalAudioSightings(to: validated.absoluteString)
        } catch {
            self.hubConnected = false
        }
    }

    private func syncPendingLocalAudioSightings(to hubURL: String) async {
        let pending = localFieldSightings.filter { $0.isLocalOnly && $0.mediaType == .audio }
        guard !pending.isEmpty else { return }

        var syncedCount = 0
        for item in pending {
            guard let fname = item.localAudioFilename else { continue }
            let fileURL = BirdAudioRecorderService.localAudioURL(for: fname)
            guard let data = try? Data(contentsOf: fileURL) else { continue }
            do {
                let uploaded = try await api.uploadAudioSighting(
                    hubURL: hubURL,
                    audioData: data,
                    species: item.displaySpecies,
                    confidence: item.classifierConfidence,
                    durationSec: item.audioDurationSec,
                    vocalizationType: item.behavior,
                    fieldNote: item.fieldNote,
                    userNotes: item.userNotes,
                    locationLabel: item.locationLabel
                )
                if item.imagePath.hasPrefix("localfile://") {
                    setLocalPhotoAttachment(item.imagePath, forSightingId: uploaded.sightingId)
                }
                localFieldSightings.removeAll { $0.id == item.id }
                syncedCount += 1
            } catch {
                // Keep locally until hub is reachable
            }
        }
        if syncedCount > 0 {
            saveLocalFieldSightings()
            showToast("Synced \(syncedCount) on-the-go bird song\(syncedCount == 1 ? "" : "s") to your home hub!")
            if let refreshed = try? await api.fetchSightings(hubURL: hubURL) {
                self.remoteSightings = applyingLocalPhotoAttachments(refreshed)
            }
        }
    }

    // MARK: - Showcase & Spotlight Guided Tour Lifecycle

    private func initShowcaseState(realCount: Int) {
        hasInitializedShowcase = true
        let tourDone = UserDefaults.standard.bool(forKey: Self.tourDoneKey)
        let explicitRaw = UserDefaults.standard.object(forKey: Self.showcaseKey) as? Bool

        if realCount > 0 {
            showcaseActive = explicitRaw ?? false
        } else if let explicitRaw {
            showcaseActive = explicitRaw
        } else {
            showcaseActive = true
        }

        if !tourDone && realCount == 0 && showcaseActive {
            Task {
                try? await Task.sleep(nanoseconds: 450_000_000)
                if !self.tourOpen {
                    self.openTour(step: 0)
                }
            }
        }
    }

    func setShowcaseEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: Self.showcaseKey)
        showcaseActive = enabled
        if !enabled { closeTourOnly() }
        Task { await pushPreferencesPatch(["showcase_enabled": enabled]) }
    }

    func autoClearSamplesOnRealCapture() {
        UserDefaults.standard.set(true, forKey: Self.tourDoneKey)
        UserDefaults.standard.set(false, forKey: Self.showcaseKey)
        showcaseActive = false
        closeTourOnly()
        Task { await pushPreferencesPatch(["tour_done": true, "showcase_enabled": false]) }
    }

    func openTour(step: Int) {
        let clamped = max(0, min(TourStep.allSteps.count - 1, step))
        tourStep = clamped
        selectedTab = TourStep.allSteps[clamped].tab
        withAnimation(.easeInOut(duration: 0.25)) {
            tourOpen = true
        }
    }

    func stepTour(delta: Int) {
        let next = tourStep + delta
        if next >= TourStep.allSteps.count {
            closeTourOnly()
            selectedTab = .feed
            return
        }
        if next >= 0 {
            openTour(step: next)
        }
    }

    func closeTourOnly() {
        UserDefaults.standard.set(true, forKey: Self.tourDoneKey)
        withAnimation(.easeInOut(duration: 0.2)) {
            tourOpen = false
        }
        Task { await pushPreferencesPatch(["tour_done": true]) }
    }

    // MARK: - Cross-Device Cloud Sync (User Preferences + User Life List + APNs Registration)

    func pushPreferencesPatch(_ patch: [String: Any]) async {
        guard auth.isSignedIn else { return }
        await auth.patchUserPreferences(patch)
    }

    func syncCloudAccountState() async {
        guard auth.isSignedIn else {
            cloudSyncedSightings = []
            return
        }

        // 1. Pull saved user preferences (Day/Night schedule, Tour, Showcase, AI threshold, Quiet Hours)
        if let prefs = await auth.fetchUserPreferences() {
            if let sched = AppearanceSchedule(rawValue: prefs.themeMode) {
                themeManager?.schedule = sched
            }
            if prefs.tourDone {
                UserDefaults.standard.set(true, forKey: Self.tourDoneKey)
            }
            UserDefaults.standard.set(prefs.showcaseEnabled, forKey: Self.showcaseKey)
            if totalRealSightingsCount == 0 {
                showcaseActive = prefs.showcaseEnabled
            }
            minConfidencePct = (prefs.minConfidence * 100.0).rounded()
            countryIso3 = prefs.countryIso3
            admin1Region = prefs.admin1Region
            PushNotificationManager.shared.pushEnabled = prefs.pushEnabled
            PushNotificationManager.shared.quietStartHour = prefs.quietStartHour
            PushNotificationManager.shared.quietEndHour = prefs.quietEndHour
        }

        // 2. Push any local catches / hub sightings to the user's cloud Life List
        let toUpload = (localFieldSightings + remoteSightings)
            .filter { !$0.isSample && $0.isBird }
            .map { lifeListPayload(for: $0) }
        if !toUpload.isEmpty {
            await auth.upsertUserLifeListEntries(toUpload)
        }

        // 3. Pull merged user Life List entries from cloud (created on Web Prod or another iPhone!)
        let cloudEntries = await auth.fetchUserLifeList()
        self.cloudSyncedSightings = cloudEntries.map { dto in
            Sighting(
                id: dto.id,
                deviceId: dto.sourceDevice,
                timestamp: dto.timestamp,
                imagePath: dto.imageUrl,
                thumbPath: nil,
                triggerReason: dto.mediaType == "audio" ? "audio_field_catch" : "cloud_sync",
                distanceMm: 0,
                classifierSpecies: dto.species,
                classifierConfidence: dto.confidence,
                top3Json: nil,
                verifiedSpecies: dto.species,
                isBird: true,
                plumageNotes: dto.locationLabel.isEmpty ? "Synced across devices" : "Synced • \(dto.locationLabel)",
                behavior: dto.mediaType == "audio" ? "Bird Song Catch" : "Synced Sighting",
                fieldNote: dto.fieldNote,
                seedLow: false,
                userCorrectedSpecies: nil,
                favorite: dto.favorite,
                userNotes: dto.userNotes,
                mediaType: dto.mediaType == "audio" ? .audio : .photo,
                audioPath: dto.audioUrl,
                audioDurationSec: dto.audioDurationSec,
                locationLabel: dto.locationLabel,
                isSample: false,
                isLocalOnly: false,
                localAudioFilename: nil
            )
        }
        if !self.cloudSyncedSightings.isEmpty && showcaseActive {
            showcaseActive = false
        }
    }

    func registerPushTokenEverywhere() async {
        let pm = PushNotificationManager.shared
        guard !pm.apnsDeviceToken.isEmpty else { return }
        // Register on Prod Account Server
        await pm.registerTokenWithServer(baseURL: auth.accountServerURL, bearerToken: auth.sessionToken)
        // Also register on Local Home Hub when on Wi-Fi so backyard feeder triggers APNs directly!
        if networkGuard.isOnWiFi, let local = try? LocalNetworkGuard.validateLocalHubURL(networkGuard.activeHubURL) {
            await pm.registerTokenWithServer(baseURL: local.absoluteString, bearerToken: auth.sessionToken)
        }
    }

    func replayTour() {
        showcaseActive = true
        UserDefaults.standard.set(true, forKey: Self.showcaseKey)
        openTour(step: 0)
    }

    // MARK: - Strictly LAN-Authorized Feeder Remote Control Actions

    func checkForFeederFirmwareUpdate() async {
        guard !isCheckingOta else { return }
        isCheckingOta = true
        defer { isCheckingOta = false }

        if networkGuard.isOnWiFi,
           let host = networkGuard.preferredLiveFeed?.cameraHost,
           !host.isEmpty,
           let url = try? LocalNetworkGuard.validateLiveCameraPreviewURL(host) {
            do {
                _ = try await api.triggerLocalOtaCheck(cameraURL: url)
                showToast("Feeder checking for OTA update now...")
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                await refreshAll()
                return
            } catch {
                // Fall through to cloud status refresh if feeder is currently sleeping
            }
        }
        await refreshAll()
        showToast("Feeder auto-checks for OTA updates on its next check-in (currently v\(feederStatus.fwVersion)).")
    }

    func queueRemoteSnapshot() async {
        do {
            let auth = try networkGuard.authorizeRemoteControl(
                for: networkGuard.activeDeviceId,
                hubURL: networkGuard.activeHubURL
            )
            try await api.queueRemoteSnapshot(hubURL: auth.url, deviceId: networkGuard.activeDeviceId, apiKey: auth.apiKey)
            showAlert(
                title: "Snapshot Queued",
                message: "Your paired feeder (\(networkGuard.activeDeviceId)) on this Wi-Fi network will snap a live photo on its next wake."
            )
            await refreshAll()
        } catch {
            showAlert(title: "Local Network Control Blocked", message: error.localizedDescription)
        }
    }

    func triggerUSBSnap() async {
        guard flags.usbSnapBench else {
            showAlert(
                title: "Dev-Only Feature",
                message: "USB Snap is strictly disabled in Production builds. Enable it only in Dev mode."
            )
            return
        }
        do {
            let auth = try networkGuard.authorizeRemoteControl(
                for: networkGuard.activeDeviceId,
                hubURL: networkGuard.activeHubURL
            )
            let res = try await api.triggerUSBSnap(hubURL: auth.url, deviceId: networkGuard.activeDeviceId, apiKey: auth.apiKey)
            if !res.accepted {
                lastRejected = RejectedPreview(
                    id: res.sightingId ?? UUID().uuidString,
                    species: res.species ?? "Unknown",
                    confidence: res.confidence ?? 0,
                    threshold: res.threshold ?? 0.85,
                    previewURL: "\(auth.url.absoluteString)\(res.previewUrl ?? "")"
                )
                selectedTab = .feed
            } else {
                lastRejected = nil
                autoClearSamplesOnRealCapture()
                selectedTab = .feed
                showToast("Captured \(res.species ?? "Bird") (\(Int((res.confidence ?? 0) * 100))%)!")
            }
            await refreshAll()
        } catch {
            showAlert(title: "Dev USB Snap Unavailable", message: error.localizedDescription)
        }
    }

    func refreshDevUSBPorts() async {
        guard flags.usbSnapBench else { return }
        guard let url = try? LocalNetworkGuard.validateLocalHubURL(networkGuard.activeHubURL) else {
            devUSBStatusText = "Set your local Mac Dev Hub URL to inspect USB ports."
            return
        }
        do {
            let info = try await api.fetchDevUSBPorts(hubURL: url)
            devUSBStatusText = info.esp32Detected
                ? "ESP32-S3 ready on \(info.esp32Port) (iPhone USB port safely ignored)."
                : "No ESP32-S3 detected on Mac USB-C yet (iPhone port automatically skipped)."
        } catch {
            devUSBStatusText = "Dev USB Bench unreachable: \(error.localizedDescription)"
        }
    }

    // MARK: - Phone Camera Bird Photo Capture (Works Online & Offline!)

    static var photosDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("BirdPhotos", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func localPhotoURL(for filename: String) -> URL {
        photosDirectory.appendingPathComponent(filename)
    }

    func saveLocalPhotoData(_ jpegData: Data) -> String? {
        let fname = "cam-\(UUID().uuidString.prefix(10)).jpg"
        let dest = Self.localPhotoURL(for: fname)
        do {
            try jpegData.write(to: dest, options: .atomic)
            return fname
        } catch {
            return nil
        }
    }

    func classifyPhonePhotoOnServer(jpegData: Data, locationLabel: String) async -> MobilePhotoUploadResponse? {
        // Prefer local home hub on Wi-Fi; fall back to Production account server when on the go!
        let targetURL: URL?
        if hubConnected, let hub = try? LocalNetworkGuard.validateFeederHubURL(networkGuard.activeHubURL) {
            targetURL = hub
        } else {
            targetURL = URL(string: auth.accountServerURL)
        }
        guard let base = targetURL else { return nil }
        return try? await api.uploadMobileBirdPhoto(
            baseURL: base,
            jpegData: jpegData,
            species: "",
            userNotes: "",
            locationLabel: locationLabel,
            force: false,
            bearerToken: auth.sessionToken
        )
    }

    func savePhoneCameraBirdSighting(
        jpegData: Data,
        species: String,
        confidence: Double,
        fieldNote: String,
        userNotes: String,
        locationLabel: String,
        top3: [Top3Candidate]
    ) async {
        let cleanSpecies = species.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalSpecies = cleanSpecies.isEmpty ? "Unidentified Bird" : cleanSpecies
        let finalLoc = locationLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "iPhone Camera"
            : locationLabel.trimmingCharacters(in: .whitespacesAndNewlines)

        // Try uploading directly to connected hub (or signed-in Prod account server)
        if hubConnected, let validURL = try? LocalNetworkGuard.validateFeederHubURL(networkGuard.activeHubURL) {
            if let _ = try? await api.uploadMobileBirdPhoto(
                baseURL: validURL,
                jpegData: jpegData,
                species: finalSpecies,
                userNotes: userNotes,
                locationLabel: finalLoc,
                force: true,
                bearerToken: auth.sessionToken
            ) {
                autoClearSamplesOnRealCapture()
                showToast("Saved \(finalSpecies) photo to Feed & Life List!")
                await refreshAll()
                return
            }
        }

        // Save cleanly on device so on-the-go photos work offline immediately!
        guard let filename = saveLocalPhotoData(jpegData) else {
            showAlert(title: "Save Error", message: "Could not write photo to local storage.")
            return
        }
        let top3JsonStr: String = {
            let list = top3.isEmpty ? [Top3Candidate(species: finalSpecies, confidence: confidence)] : top3
            if let d = try? JSONEncoder().encode(list), let s = String(data: d, encoding: .utf8) {
                return s
            }
            return "[]"
        }()
        let entry = Sighting(
            id: "local-cam-\(UUID().uuidString.prefix(10))",
            deviceId: "iphone-camera",
            timestamp: Date().timeIntervalSince1970,
            imagePath: "localfile://\(filename)",
            thumbPath: nil,
            triggerReason: "phone_camera",
            distanceMm: 0,
            classifierSpecies: finalSpecies,
            classifierConfidence: confidence,
            top3Json: top3JsonStr,
            verifiedSpecies: finalSpecies,
            isBird: true,
            plumageNotes: "Captured on iPhone Camera",
            behavior: "Photographed in the field",
            fieldNote: fieldNote.isEmpty ? "Captured with iPhone camera (\(finalLoc))." : fieldNote,
            seedLow: false,
            userCorrectedSpecies: nil,
            favorite: false,
            userNotes: userNotes,
            mediaType: .photo,
            audioPath: "",
            audioDurationSec: 0,
            locationLabel: finalLoc,
            isSample: false,
            isLocalOnly: true,
            localAudioFilename: nil
        )
        localFieldSightings.insert(entry, at: 0)
        saveLocalFieldSightings()
        autoClearSamplesOnRealCapture()
        Task { await syncCloudAccountState() }
        showToast("Added \(finalSpecies) photo to your Life List!")
    }

    func promoteRejected(speciesName: String) async {
        guard let rejected = lastRejected else { return }
        do {
            let auth = try networkGuard.authorizeRemoteControl(
                for: networkGuard.activeDeviceId,
                hubURL: networkGuard.activeHubURL
            )
            try await api.promoteRejectedPreview(
                hubURL: auth.url,
                sightingId: rejected.id,
                species: speciesName,
                confidence: rejected.confidence,
                deviceId: networkGuard.activeDeviceId,
                apiKey: auth.apiKey,
                bearerToken: self.auth.sessionToken
            )
            lastRejected = nil
            autoClearSamplesOnRealCapture()
            await refreshAll()
        } catch {
            showAlert(title: "Save Failed", message: error.localizedDescription)
        }
    }

    func saveFeederSettings() async {
        do {
            let auth = try networkGuard.authorizeRemoteControl(
                for: networkGuard.activeDeviceId,
                hubURL: networkGuard.activeHubURL
            )
            try await api.updateFeederSettings(
                hubURL: auth.url,
                deviceId: networkGuard.activeDeviceId,
                apiKey: auth.apiKey,
                minConfidence: minConfidencePct / 100.0,
                countryIso3: countryIso3.uppercased(),
                admin1Region: admin1Region.uppercased(),
                cooldownSec: cooldownSec
            )
            showToast("Settings saved! Auto-accept gate ≥ \(Int(minConfidencePct))%.")
            await refreshAll()
        } catch {
            showAlert(title: "Could Not Save Settings", message: error.localizedDescription)
        }
    }

    // MARK: - Sightings Edits & Favorites

    private func lifeListPayload(for s: Sighting) -> [String: Any] {
        [
            "id": s.id,
            "species": s.displaySpecies,
            "media_type": s.mediaType.rawValue,
            "confidence": s.classifierConfidence,
            "timestamp": Int(s.timestamp),
            "location_label": s.locationLabel,
            "field_note": s.fieldNote,
            "user_notes": s.userNotes,
            "image_url": s.imagePath.hasPrefix("http") ? s.imagePath : "",
            "audio_url": s.audioPath.hasPrefix("http") ? s.audioPath : "",
            "audio_duration_sec": s.audioDurationSec,
            "favorite": s.favorite,
            "source_device": s.deviceId
        ]
    }

    func toggleFavorite(for sighting: Sighting) async {
        let nextFav = !sighting.favorite
        if sighting.isSample {
            if let idx = sampleSightings.firstIndex(where: { $0.id == sighting.id }) {
                sampleSightings[idx].favorite = nextFav
            }
            return
        }

        let isInLocal = sighting.isLocalOnly || localFieldSightings.contains(where: { $0.id == sighting.id })
        let isInRemote = remoteSightings.contains(where: { $0.id == sighting.id })
        let isInCloud = cloudSyncedSightings.contains(where: { $0.id == sighting.id })

        var updatedEntry: Sighting?
        if let idx = localFieldSightings.firstIndex(where: { $0.id == sighting.id }) {
            localFieldSightings[idx].favorite = nextFav
            saveLocalFieldSightings()
            updatedEntry = localFieldSightings[idx]
        }
        if let idx = cloudSyncedSightings.firstIndex(where: { $0.id == sighting.id }) {
            cloudSyncedSightings[idx].favorite = nextFav
            updatedEntry = updatedEntry ?? cloudSyncedSightings[idx]
        }
        if let idx = remoteSightings.firstIndex(where: { $0.id == sighting.id }) {
            remoteSightings[idx].favorite = nextFav
            updatedEntry = updatedEntry ?? remoteSightings[idx]
        }

        if isInRemote {
            try? await api.patchSighting(
                hubURL: networkGuard.activeHubURL,
                sightingId: sighting.id,
                favorite: nextFav,
                apiKey: networkGuard.activeApiKey,
                bearerToken: auth.sessionToken
            )
        }
        if auth.isSignedIn, (isInCloud || isInLocal || isInRemote) {
            let payloadTarget: Sighting
            if let entry = updatedEntry {
                payloadTarget = entry
            } else {
                var copy = sighting
                copy.favorite = nextFav
                payloadTarget = copy
            }
            let ok = await auth.upsertUserLifeListEntries([lifeListPayload(for: payloadTarget)])
            if !ok && isInCloud && !isInLocal && !isInRemote {
                if let idx = cloudSyncedSightings.firstIndex(where: { $0.id == sighting.id }) {
                    cloudSyncedSightings[idx].favorite = !nextFav
                }
                showAlert(title: "Sync Failed", message: "Could not update favorite on your cloud Life List.")
            }
        }
    }

    func updateSighting(_ sighting: Sighting, species: String, userNotes: String) async {
        let cleanSpecies = species.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanNotes = userNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanSpecies.isEmpty else {
            showAlert(title: "Invalid Species", message: "Species name cannot be empty.")
            return
        }

        let isInLocal = sighting.isLocalOnly || localFieldSightings.contains(where: { $0.id == sighting.id })
        let isInRemote = remoteSightings.contains(where: { $0.id == sighting.id })
        let isInCloud = cloudSyncedSightings.contains(where: { $0.id == sighting.id })

        if isInLocal {
            var updated: Sighting?
            if let idx = localFieldSightings.firstIndex(where: { $0.id == sighting.id }) {
                localFieldSightings[idx].userCorrectedSpecies = cleanSpecies
                localFieldSightings[idx].verifiedSpecies = cleanSpecies
                localFieldSightings[idx].userNotes = cleanNotes
                saveLocalFieldSightings()
                updated = localFieldSightings[idx]
            }
            if let idx = cloudSyncedSightings.firstIndex(where: { $0.id == sighting.id }) {
                cloudSyncedSightings[idx].userCorrectedSpecies = cleanSpecies
                cloudSyncedSightings[idx].verifiedSpecies = cleanSpecies
                cloudSyncedSightings[idx].userNotes = cleanNotes
                updated = updated ?? cloudSyncedSightings[idx]
            }
            if auth.isSignedIn, let entry = updated {
                await auth.upsertUserLifeListEntries([lifeListPayload(for: entry)])
            }
            showToast("Updated field entry.")
            return
        }

        if isInCloud && !isInRemote {
            guard let idx = cloudSyncedSightings.firstIndex(where: { $0.id == sighting.id }) else { return }
            let previous = cloudSyncedSightings[idx]
            var updated = previous
            updated.userCorrectedSpecies = cleanSpecies
            updated.verifiedSpecies = cleanSpecies
            updated.userNotes = cleanNotes
            cloudSyncedSightings[idx] = updated

            let ok = await auth.upsertUserLifeListEntries([lifeListPayload(for: updated)])
            if ok {
                showToast("Saved changes to cloud Life List.")
            } else {
                cloudSyncedSightings[idx] = previous
                showAlert(title: "Update Failed", message: "Could not save changes to your cloud Life List.")
            }
            return
        }

        do {
            try await api.patchSighting(
                hubURL: networkGuard.activeHubURL,
                sightingId: sighting.id,
                species: cleanSpecies,
                userNotes: cleanNotes,
                apiKey: networkGuard.activeApiKey,
                bearerToken: auth.sessionToken
            )
            if let idx = remoteSightings.firstIndex(where: { $0.id == sighting.id }) {
                remoteSightings[idx].userCorrectedSpecies = cleanSpecies
                remoteSightings[idx].verifiedSpecies = cleanSpecies
                remoteSightings[idx].userNotes = cleanNotes
            }
            if let idx = cloudSyncedSightings.firstIndex(where: { $0.id == sighting.id }) {
                cloudSyncedSightings[idx].userCorrectedSpecies = cleanSpecies
                cloudSyncedSightings[idx].verifiedSpecies = cleanSpecies
                cloudSyncedSightings[idx].userNotes = cleanNotes
                if auth.isSignedIn {
                    await auth.upsertUserLifeListEntries([lifeListPayload(for: cloudSyncedSightings[idx])])
                }
            }
            await refreshAll()
            showToast("Saved changes.")
        } catch {
            showAlert(title: "Update Failed", message: error.localizedDescription)
        }
    }

    func deleteSighting(_ sighting: Sighting) async {
        let isInLocal = sighting.isLocalOnly || localFieldSightings.contains(where: { $0.id == sighting.id })
        let isInRemote = remoteSightings.contains(where: { $0.id == sighting.id })
        let isInCloud = cloudSyncedSightings.contains(where: { $0.id == sighting.id })

        if isInLocal {
            if let fname = sighting.localAudioFilename {
                try? FileManager.default.removeItem(at: BirdAudioRecorderService.localAudioURL(for: fname))
            }
            if sighting.imagePath.hasPrefix("localfile://") {
                let pName = String(sighting.imagePath.dropFirst("localfile://".count))
                try? FileManager.default.removeItem(at: Self.localPhotoURL(for: pName))
            }
            removeLocalPhotoAttachment(forSightingId: sighting.id)
            localFieldSightings.removeAll { $0.id == sighting.id }
            saveLocalFieldSightings()
            if isInCloud || auth.isSignedIn {
                await auth.deleteUserLifeListEntry(id: sighting.id)
                cloudSyncedSightings.removeAll { $0.id == sighting.id }
            }
            showToast("Deleted field entry.")
            return
        }

        if isInCloud && !isInRemote {
            let ok = await auth.deleteUserLifeListEntry(id: sighting.id)
            if ok {
                removeLocalPhotoAttachment(forSightingId: sighting.id)
                cloudSyncedSightings.removeAll { $0.id == sighting.id }
                showToast("Deleted synced sighting.")
            } else {
                showAlert(title: "Delete Failed", message: "Could not delete sighting from your cloud Life List.")
            }
            return
        }

        do {
            try await api.deleteSighting(
                hubURL: networkGuard.activeHubURL,
                sightingId: sighting.id,
                apiKey: networkGuard.activeApiKey,
                bearerToken: auth.sessionToken
            )
            removeLocalPhotoAttachment(forSightingId: sighting.id)
            remoteSightings.removeAll { $0.id == sighting.id }
            if isInCloud || auth.isSignedIn {
                await auth.deleteUserLifeListEntry(id: sighting.id)
                cloudSyncedSightings.removeAll { $0.id == sighting.id }
            }
            await refreshAll()
            showToast("Deleted sighting.")
        } catch {
            showAlert(title: "Delete Failed", message: error.localizedDescription)
        }
    }

    // MARK: - On-the-Go Bird Song Capture & Life List Saving

    func identifyCapturedAudioWithHub(_ recording: CapturedBirdRecording) async -> AudioIdentificationResult? {
        guard hubConnected,
              let url = try? LocalNetworkGuard.validateFeederHubURL(networkGuard.activeHubURL),
              let data = try? Data(contentsOf: recording.fileURL) else {
            return nil
        }
        let hint = recording.offlineCandidates.first?.species ?? ""
        return try? await api.identifyBirdAudio(
            hubURL: url.absoluteString,
            audioData: data,
            hintSpecies: hint,
            region: "\(countryIso3) / \(admin1Region)"
        )
    }

    func saveBirdSongToLifeList(
        recording: CapturedBirdRecording,
        species: String,
        confidence: Double,
        vocalizationType: String,
        fieldNote: String,
        userNotes: String,
        locationLabel: String,
        top3: [Top3Candidate],
        attachedPhotoData: Data? = nil
    ) async {
        let top3JsonStr: String
        if let d = try? JSONEncoder().encode(top3), let s = String(data: d, encoding: .utf8) {
            top3JsonStr = s
        } else {
            top3JsonStr = "[]"
        }

        let cleanSpecies = species.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalSpecies = cleanSpecies.isEmpty ? "Unidentified Songbird" : cleanSpecies
        let finalLocation = locationLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "On the Go"
            : locationLabel.trimmingCharacters(in: .whitespacesAndNewlines)

        // Always persist any attached photo locally BEFORE attempting hub upload so it is never discarded
        var localPhotoPath = ""
        if let photoData = attachedPhotoData, let photoFile = saveLocalPhotoData(photoData) {
            localPhotoPath = "localfile://\(photoFile)"
        }

        // Try immediate sync if home hub is reachable on Wi-Fi, otherwise save locally for offline use & auto-sync!
        if hubConnected,
           let validURL = try? LocalNetworkGuard.validateLocalHubURL(networkGuard.activeHubURL),
           let data = try? Data(contentsOf: recording.fileURL) {
            do {
                let uploaded = try await api.uploadAudioSighting(
                    hubURL: validURL.absoluteString,
                    audioData: data,
                    species: finalSpecies,
                    confidence: confidence,
                    durationSec: recording.durationSec,
                    vocalizationType: vocalizationType,
                    fieldNote: fieldNote,
                    userNotes: userNotes,
                    locationLabel: finalLocation
                )
                if !localPhotoPath.isEmpty {
                    setLocalPhotoAttachment(localPhotoPath, forSightingId: uploaded.sightingId)
                }
                autoClearSamplesOnRealCapture()
                showToast(localPhotoPath.isEmpty
                    ? "Added \(finalSpecies) song to Life List & synced to hub!"
                    : "Added \(finalSpecies) song + photo to Life List & synced to hub!")
                await refreshAll()
                return
            } catch {
                // Fall through to local offline persistence so the catch is never lost!
            }
        }

        let newSighting = Sighting(
            id: "local-aud-\(UUID().uuidString.prefix(10))",
            deviceId: "iphone-field-mic",
            timestamp: Date().timeIntervalSince1970,
            imagePath: localPhotoPath,
            thumbPath: nil,
            triggerReason: "audio_field_catch",
            distanceMm: 0,
            classifierSpecies: finalSpecies,
            classifierConfidence: confidence,
            top3Json: top3JsonStr,
            verifiedSpecies: finalSpecies,
            isBird: true,
            plumageNotes: "Peak \(Int(recording.dominantFreqHz)) Hz • \(vocalizationType)",
            behavior: vocalizationType,
            fieldNote: fieldNote,
            seedLow: false,
            userCorrectedSpecies: nil,
            favorite: false,
            userNotes: userNotes,
            mediaType: .audio,
            audioPath: "",
            audioDurationSec: recording.durationSec,
            locationLabel: finalLocation,
            isSample: false,
            isLocalOnly: true,
            localAudioFilename: recording.localFilename
        )
        localFieldSightings.insert(newSighting, at: 0)
        saveLocalFieldSightings()
        autoClearSamplesOnRealCapture()
        Task { await syncCloudAccountState() }
        showToast("Added \(finalSpecies) song to your Life List! (Will sync on Home Wi-Fi)")
    }

    // MARK: - Local Offline Persistence

    private static var localSightingsURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent(localSightingsFilename)
    }

    private func loadLocalFieldSightings() {
        guard let data = try? Data(contentsOf: Self.localSightingsURL),
              let decoded = try? JSONDecoder().decode([Sighting].self, from: data) else {
            return
        }
        self.localFieldSightings = decoded
    }

    private func saveLocalFieldSightings() {
        if let data = try? JSONEncoder().encode(localFieldSightings) {
            try? data.write(to: Self.localSightingsURL, options: .atomic)
        }
    }

    private func loadAudioPhotoAttachments() {
        if let saved = UserDefaults.standard.dictionary(forKey: Self.audioPhotoAttachmentsKey) as? [String: String] {
            audioPhotoAttachments = saved
        }
    }

    private func setLocalPhotoAttachment(_ localPhotoPath: String, forSightingId id: String) {
        audioPhotoAttachments[id] = localPhotoPath
        UserDefaults.standard.set(audioPhotoAttachments, forKey: Self.audioPhotoAttachmentsKey)
    }

    private func removeLocalPhotoAttachment(forSightingId id: String) {
        guard let existing = audioPhotoAttachments.removeValue(forKey: id) else { return }
        UserDefaults.standard.set(audioPhotoAttachments, forKey: Self.audioPhotoAttachmentsKey)
        if existing.hasPrefix("localfile://") {
            let pName = String(existing.dropFirst("localfile://".count))
            try? FileManager.default.removeItem(at: Self.localPhotoURL(for: pName))
        }
    }

    private func applyingLocalPhotoAttachments(_ sightings: [Sighting]) -> [Sighting] {
        guard !audioPhotoAttachments.isEmpty else { return sightings }
        return sightings.map { s in
            guard s.imagePath.isEmpty, let attached = audioPhotoAttachments[s.id] else { return s }
            return Sighting(
                id: s.id,
                deviceId: s.deviceId,
                timestamp: s.timestamp,
                imagePath: attached,
                thumbPath: s.thumbPath,
                triggerReason: s.triggerReason,
                distanceMm: s.distanceMm,
                classifierSpecies: s.classifierSpecies,
                classifierConfidence: s.classifierConfidence,
                top3Json: s.top3Json,
                verifiedSpecies: s.verifiedSpecies,
                isBird: s.isBird,
                plumageNotes: s.plumageNotes,
                behavior: s.behavior,
                fieldNote: s.fieldNote,
                seedLow: s.seedLow,
                userCorrectedSpecies: s.userCorrectedSpecies,
                favorite: s.favorite,
                userNotes: s.userNotes,
                mediaType: s.mediaType,
                audioPath: s.audioPath,
                audioDurationSec: s.audioDurationSec,
                locationLabel: s.locationLabel,
                isSample: s.isSample,
                isLocalOnly: s.isLocalOnly,
                localAudioFilename: s.localAudioFilename
            )
        }
    }

    // MARK: - Media URL Helpers

    func resolvedImageURL(for path: String) -> URL? {
        if path.isEmpty || path.hasPrefix("bundle://") { return nil }
        if path.hasPrefix("http://") || path.hasPrefix("https://") {
            return URL(string: path)
        }
        return URL(string: "\(networkGuard.activeHubURL)\(path)")
    }

    func resolvedAudioURL(for path: String) -> URL? {
        if path.isEmpty { return nil }
        if path.hasPrefix("http://") || path.hasPrefix("https://") {
            return URL(string: path)
        }
        return URL(string: "\(networkGuard.activeHubURL)\(path)")
    }

    func showToast(_ message: String) {
        withAnimation { toastMessage = message }
        Task {
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            if self.toastMessage == message {
                withAnimation { self.toastMessage = nil }
            }
        }
    }

    func showAlert(title: String, message: String) {
        alertTitle = title
        alertMessage = message
    }
}
