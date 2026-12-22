import Foundation

enum AppTab: String, CaseIterable, Identifiable {
    case feed
    case listen
    case lifelist
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .feed: return "Feed"
        case .listen: return "Song Catch"
        case .lifelist: return "Life List"
        case .settings: return "Feeder"
        }
    }

    var icon: String {
        switch self {
        case .feed: return "house.fill"
        case .listen: return "waveform.badge.mic"
        case .lifelist: return "trophy.fill"
        case .settings: return "slider.horizontal.3"
        }
    }
}

enum SightingMediaType: String, Codable {
    case photo
    case audio
}

struct Top3Candidate: Codable, Hashable, Identifiable {
    var id: String { species }
    let species: String
    let confidence: Double
}

struct Sighting: Identifiable, Codable, Hashable {
    let id: String
    let deviceId: String
    let timestamp: TimeInterval
    let imagePath: String
    let thumbPath: String?
    let triggerReason: String
    let distanceMm: Int
    let classifierSpecies: String
    let classifierConfidence: Double
    let top3Json: String?
    var verifiedSpecies: String
    var isBird: Bool
    var plumageNotes: String
    var behavior: String
    var fieldNote: String
    var seedLow: Bool
    var userCorrectedSpecies: String?
    var favorite: Bool
    var userNotes: String
    var mediaType: SightingMediaType
    var audioPath: String
    var audioDurationSec: Double
    var locationLabel: String
    var isSample: Bool
    var isLocalOnly: Bool
    var localAudioFilename: String?

    var displaySpecies: String {
        if let corr = userCorrectedSpecies, !corr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return corr
        }
        return verifiedSpecies.isEmpty ? "Unknown Bird" : verifiedSpecies
    }

    var top3Candidates: [Top3Candidate] {
        guard let raw = top3Json, let data = raw.data(using: .utf8) else {
            return [Top3Candidate(species: displaySpecies, confidence: classifierConfidence)]
        }
        if let decoded = try? JSONDecoder().decode([Top3Candidate].self, from: data), !decoded.isEmpty {
            return decoded
        }
        return [Top3Candidate(species: displaySpecies, confidence: classifierConfidence)]
    }

    var confidencePercent: Int {
        Int((classifierConfidence * 100.0).rounded())
    }

    var formattedDate: String {
        let date = Date(timeIntervalSince1970: timestamp)
        let f = DateFormatter()
        f.dateFormat = "MMM d, h:mm a"
        return f.string(from: date)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case deviceId = "device_id"
        case timestamp
        case imagePath = "image_path"
        case thumbPath = "thumb_path"
        case triggerReason = "trigger_reason"
        case distanceMm = "distance_mm"
        case classifierSpecies = "classifier_species"
        case classifierConfidence = "classifier_confidence"
        case top3Json = "top3_json"
        case verifiedSpecies = "verified_species"
        case isBird = "is_bird"
        case plumageNotes = "plumage_notes"
        case behavior
        case fieldNote = "field_note"
        case seedLow = "seed_low"
        case userCorrectedSpecies = "user_corrected_species"
        case favorite
        case userNotes = "user_notes"
        case mediaType = "media_type"
        case audioPath = "audio_path"
        case audioDurationSec = "audio_duration_sec"
        case locationLabel = "location_label"
        case isSample
        case isLocalOnly
        case localAudioFilename
    }

    init(
        id: String,
        deviceId: String = "feeder-01",
        timestamp: TimeInterval,
        imagePath: String = "",
        thumbPath: String? = nil,
        triggerReason: String = "bird_perch",
        distanceMm: Int = 220,
        classifierSpecies: String = "",
        classifierConfidence: Double = 0.90,
        top3Json: String? = nil,
        verifiedSpecies: String,
        isBird: Bool = true,
        plumageNotes: String = "",
        behavior: String = "",
        fieldNote: String = "",
        seedLow: Bool = false,
        userCorrectedSpecies: String? = nil,
        favorite: Bool = false,
        userNotes: String = "",
        mediaType: SightingMediaType = .photo,
        audioPath: String = "",
        audioDurationSec: Double = 0,
        locationLabel: String = "",
        isSample: Bool = false,
        isLocalOnly: Bool = false,
        localAudioFilename: String? = nil
    ) {
        self.id = id
        self.deviceId = deviceId
        self.timestamp = timestamp
        self.imagePath = imagePath
        self.thumbPath = thumbPath
        self.triggerReason = triggerReason
        self.distanceMm = distanceMm
        self.classifierSpecies = classifierSpecies
        self.classifierConfidence = classifierConfidence
        self.top3Json = top3Json
        self.verifiedSpecies = verifiedSpecies
        self.isBird = isBird
        self.plumageNotes = plumageNotes
        self.behavior = behavior
        self.fieldNote = fieldNote
        self.seedLow = seedLow
        self.userCorrectedSpecies = userCorrectedSpecies
        self.favorite = favorite
        self.userNotes = userNotes
        self.mediaType = mediaType
        self.audioPath = audioPath
        self.audioDurationSec = audioDurationSec
        self.locationLabel = locationLabel
        self.isSample = isSample
        self.isLocalOnly = isLocalOnly
        self.localAudioFilename = localAudioFilename
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        deviceId = try c.decodeIfPresent(String.self, forKey: .deviceId) ?? "feeder-01"
        timestamp = try c.decodeIfPresent(TimeInterval.self, forKey: .timestamp) ?? Date().timeIntervalSince1970
        imagePath = try c.decodeIfPresent(String.self, forKey: .imagePath) ?? ""
        thumbPath = try c.decodeIfPresent(String.self, forKey: .thumbPath)
        triggerReason = try c.decodeIfPresent(String.self, forKey: .triggerReason) ?? "bird_perch"
        distanceMm = try c.decodeIfPresent(Int.self, forKey: .distanceMm) ?? 0
        classifierSpecies = try c.decodeIfPresent(String.self, forKey: .classifierSpecies) ?? ""
        classifierConfidence = try c.decodeIfPresent(Double.self, forKey: .classifierConfidence) ?? 0.0
        top3Json = try c.decodeIfPresent(String.self, forKey: .top3Json)
        verifiedSpecies = try c.decodeIfPresent(String.self, forKey: .verifiedSpecies) ?? "Unknown"
        if let b = try? c.decode(Bool.self, forKey: .isBird) {
            isBird = b
        } else {
            isBird = (try c.decodeIfPresent(Int.self, forKey: .isBird) ?? 1) != 0
        }
        plumageNotes = try c.decodeIfPresent(String.self, forKey: .plumageNotes) ?? ""
        behavior = try c.decodeIfPresent(String.self, forKey: .behavior) ?? ""
        fieldNote = try c.decodeIfPresent(String.self, forKey: .fieldNote) ?? ""
        if let sl = try? c.decode(Bool.self, forKey: .seedLow) {
            seedLow = sl
        } else {
            seedLow = (try c.decodeIfPresent(Int.self, forKey: .seedLow) ?? 0) != 0
        }
        userCorrectedSpecies = try c.decodeIfPresent(String.self, forKey: .userCorrectedSpecies)
        if let f = try? c.decode(Bool.self, forKey: .favorite) {
            favorite = f
        } else {
            favorite = (try c.decodeIfPresent(Int.self, forKey: .favorite) ?? 0) != 0
        }
        userNotes = try c.decodeIfPresent(String.self, forKey: .userNotes) ?? ""
        let mtRaw = try c.decodeIfPresent(String.self, forKey: .mediaType) ?? "photo"
        mediaType = SightingMediaType(rawValue: mtRaw) ?? .photo
        audioPath = try c.decodeIfPresent(String.self, forKey: .audioPath) ?? ""
        audioDurationSec = try c.decodeIfPresent(Double.self, forKey: .audioDurationSec) ?? 0
        locationLabel = try c.decodeIfPresent(String.self, forKey: .locationLabel) ?? ""
        isSample = try c.decodeIfPresent(Bool.self, forKey: .isSample) ?? false
        isLocalOnly = try c.decodeIfPresent(Bool.self, forKey: .isLocalOnly) ?? false
        localAudioFilename = try c.decodeIfPresent(String.self, forKey: .localAudioFilename)
    }
}

struct LifeListEntry: Identifiable, Hashable {
    var id: String { species }
    let species: String
    let visits: Int
    let seenCount: Int
    let heardCount: Int
    let firstSeen: TimeInterval
    let lastSeen: TimeInterval
    let bestConfidence: Double
    let bestImage: String?
    let latestAudioPath: String?
    let latestLocalAudioFilename: String?
    let favorites: Int
    let isSample: Bool
}

struct FeederStatus: Codable {
    var deviceId: String = "feeder-01"
    var online: Bool = false
    var lastSeen: TimeInterval = 0
    var batteryMv: Int = 0
    var batteryPct: Int = 0
    var batteryValid: Bool = false
    var solarCharging: Bool = false
    var rawD3Mv: Int = 0
    var powerState: String = "usb"
    var rssi: Int = 0
    var fwVersion: String = "unknown"
    var snapshotRequested: Bool = false
    var seedLow: Bool = false
    var minConfidence: Double = 0.85
    var rejectedCount: Int = 0
    var cooldownSec: Int = 30
    var countryIso3: String = "USA"
    var admin1Region: String = "NC"
    var hasLatestFrame: Bool = false
    var latestImageUrl: String = ""

    var hasValidBattery: Bool {
        batteryValid || (batteryMv >= 2800 && batteryMv <= 4450)
    }

    var voltageString: String {
        String(format: "%.2f V", Double(batteryMv) / 1000.0)
    }

    var rawD3VoltageString: String {
        String(format: "%.2f V", Double(rawD3Mv) / 1000.0)
    }

    var shortPowerBadge: String {
        if hasValidBattery {
            return solarCharging ? "☀️ \(batteryPct)%" : "🔋 \(batteryPct)%"
        }
        return "🔌 USB"
    }

    var solarStatusLabel: String {
        if hasValidBattery {
            return solarCharging ? "Solar Charging" : "Battery Standby"
        }
        if rawD3Mv > 0 {
            return "USB / Check D3 (\(rawD3VoltageString))"
        }
        return "USB Power (No Divider)"
    }

    enum CodingKeys: String, CodingKey {
        case deviceId = "device_id"
        case online
        case lastSeen = "last_seen"
        case batteryMv = "battery_mv"
        case batteryPct = "battery_pct"
        case batteryValid = "battery_valid"
        case solarCharging = "solar_charging"
        case rawD3Mv = "raw_d3_mv"
        case powerState = "power_state"
        case rssi
        case fwVersion = "fw_version"
        case snapshotRequested = "snapshot_requested"
        case seedLow = "seed_low"
        case minConfidence = "min_confidence"
        case rejectedCount = "rejected_count"
        case cooldownSec = "cooldown_sec"
        case countryIso3 = "country_iso3"
        case admin1Region = "admin1_region"
        case hasLatestFrame = "has_latest_frame"
        case latestImageUrl = "latest_image_url"
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        deviceId = try c.decodeIfPresent(String.self, forKey: .deviceId) ?? "feeder-01"
        online = try c.decodeIfPresent(Bool.self, forKey: .online) ?? false
        lastSeen = try c.decodeIfPresent(TimeInterval.self, forKey: .lastSeen) ?? 0
        batteryMv = try c.decodeIfPresent(Int.self, forKey: .batteryMv) ?? 0
        batteryPct = try c.decodeIfPresent(Int.self, forKey: .batteryPct) ?? 0
        if let bv = try? c.decode(Bool.self, forKey: .batteryValid) {
            batteryValid = bv
        } else if let bvi = try? c.decode(Int.self, forKey: .batteryValid) {
            batteryValid = bvi != 0
        } else {
            batteryValid = (batteryMv >= 2800 && batteryMv <= 4450)
        }
        if let sc = try? c.decode(Bool.self, forKey: .solarCharging) {
            solarCharging = sc
        } else if let sci = try? c.decode(Int.self, forKey: .solarCharging) {
            solarCharging = sci != 0
        } else {
            solarCharging = false
        }
        rawD3Mv = try c.decodeIfPresent(Int.self, forKey: .rawD3Mv) ?? 0
        powerState = try c.decodeIfPresent(String.self, forKey: .powerState)
            ?? (solarCharging ? "solar_charging" : (batteryValid ? "battery" : "usb"))
        rssi = try c.decodeIfPresent(Int.self, forKey: .rssi) ?? 0
        fwVersion = try c.decodeIfPresent(String.self, forKey: .fwVersion) ?? "unknown"
        if let sr = try? c.decode(Bool.self, forKey: .snapshotRequested) {
            snapshotRequested = sr
        } else {
            snapshotRequested = (try c.decodeIfPresent(Int.self, forKey: .snapshotRequested) ?? 0) != 0
        }
        seedLow = try c.decodeIfPresent(Bool.self, forKey: .seedLow) ?? false
        minConfidence = try c.decodeIfPresent(Double.self, forKey: .minConfidence) ?? 0.85
        rejectedCount = try c.decodeIfPresent(Int.self, forKey: .rejectedCount) ?? 0
        cooldownSec = try c.decodeIfPresent(Int.self, forKey: .cooldownSec) ?? 30
        countryIso3 = try c.decodeIfPresent(String.self, forKey: .countryIso3) ?? "USA"
        admin1Region = try c.decodeIfPresent(String.self, forKey: .admin1Region) ?? "NC"
        hasLatestFrame = try c.decodeIfPresent(Bool.self, forKey: .hasLatestFrame) ?? false
        latestImageUrl = try c.decodeIfPresent(String.self, forKey: .latestImageUrl) ?? ""
    }
}

struct AnalyticsSummary: Codable {
    var totalVisits: Int = 0
    var uniqueSpecies: Int = 0
    var favoritesCount: Int = 0
    var activeDays: Int = 0
    var rejectedCount: Int = 0
    var minConfidence: Double = 0.85
    var hourlyHistogram: [Int] = Array(repeating: 0, count: 24)

    enum CodingKeys: String, CodingKey {
        case totalVisits = "total_visits"
        case uniqueSpecies = "unique_species"
        case favoritesCount = "favorites_count"
        case activeDays = "active_days"
        case rejectedCount = "rejected_count"
        case minConfidence = "min_confidence"
        case hourlyHistogram = "hourly_histogram"
    }
}

struct PairedFeeder: Identifiable, Codable, Hashable {
    var id: String { "\(hubURL)|\(deviceId)" }
    var deviceId: String
    var displayName: String
    var hubURL: String
    var pairedAt: Date
    var lastVerifiedLocalIP: String?
    var networkLabel: String
    var isFavorite: Bool = false

    enum CodingKeys: String, CodingKey {
        case deviceId, displayName, hubURL, pairedAt, lastVerifiedLocalIP, networkLabel, isFavorite
    }

    init(
        deviceId: String,
        displayName: String,
        hubURL: String,
        pairedAt: Date,
        lastVerifiedLocalIP: String? = nil,
        networkLabel: String = "Home Wi-Fi",
        isFavorite: Bool = false
    ) {
        self.deviceId = deviceId
        self.displayName = displayName
        self.hubURL = hubURL
        self.pairedAt = pairedAt
        self.lastVerifiedLocalIP = lastVerifiedLocalIP
        self.networkLabel = networkLabel
        self.isFavorite = isFavorite
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        deviceId = try c.decode(String.self, forKey: .deviceId)
        displayName = try c.decode(String.self, forKey: .displayName)
        hubURL = try c.decode(String.self, forKey: .hubURL)
        pairedAt = try c.decode(Date.self, forKey: .pairedAt)
        lastVerifiedLocalIP = try c.decodeIfPresent(String.self, forKey: .lastVerifiedLocalIP)
        networkLabel = try c.decodeIfPresent(String.self, forKey: .networkLabel) ?? "Home Wi-Fi"
        isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
    }
}

/// Resolved target camera feed for the Home Screen live view and full-screen "Hone In" viewer.
/// Selection priority (v1.6.0): first favorited paired feeder -> first paired feeder -> first LAN-discovered feeder.
struct PreferredLiveCameraFeed: Equatable {
    let deviceId: String
    let displayName: String
    let cameraHost: String
    let isFavorite: Bool
    let pairedFeederId: String?
    let isDiscoveredOnly: Bool
}

struct DiscoveredLocalHub: Identifiable, Hashable {
    let id: String
    let name: String
    let host: String
    let port: Int

    var baseURL: String {
        "http://\(host):\(port)"
    }
}

/// An ESP32-S3 bird feeder automatically discovered on the user's home Wi-Fi via mDNS (`_avianlens._tcp`).
struct DiscoveredFeederOnLAN: Identifiable, Hashable {
    let id: String
    let name: String
    let host: String
    let port: Int
    let deviceId: String
    let apiUrl: String
    let fwVersion: String
    let supportsLiveFeed: Bool

    var cameraBaseURL: String {
        port == 80 ? "http://\(host)" : "http://\(host):\(port)"
    }
}

struct LocalFeederInfoResponse: Codable {
    let deviceId: String
    let fwVersion: String
    let ip: String
    let rssi: Int
    let apiUrl: String
    let liveFeed: Bool
    let batteryMv: Int?
    let batteryPct: Int?
    let batteryValid: Bool?
    let rawD3Mv: Int?
    let solarCharging: Bool?
    let deepSleepEnabled: Bool?

    var hasValidBattery: Bool {
        if let bv = batteryValid { return bv }
        if let mv = batteryMv { return mv >= 2800 && mv <= 4450 }
        return false
    }

    var resolvedBatteryPct: Int {
        if let pct = batteryPct, hasValidBattery { return pct }
        if let mv = batteryMv, hasValidBattery {
            return max(0, min(100, (mv - 3300) * 100 / 900))
        }
        return 0
    }

    var shortPowerBadge: String {
        if hasValidBattery {
            return (solarCharging ?? false) ? "☀️ \(resolvedBatteryPct)%" : "🔋 \(resolvedBatteryPct)%"
        }
        return "🔌 USB"
    }

    enum CodingKeys: String, CodingKey {
        case ip, rssi
        case deviceId = "device_id"
        case fwVersion = "fw_version"
        case apiUrl = "api_url"
        case liveFeed = "live_feed"
        case batteryMv = "battery_mv"
        case batteryPct = "battery_pct"
        case batteryValid = "battery_valid"
        case rawD3Mv = "raw_d3_mv"
        case solarCharging = "solar_charging"
        case deepSleepEnabled = "deep_sleep_enabled"
    }
}

struct RejectedPreview: Identifiable {
    let id: String
    let species: String
    let confidence: Double
    let threshold: Double
    let previewURL: String
}

struct AudioIdentificationResult: Codable {
    let isBirdSound: Bool
    let species: String
    let confidence: Double
    let vocalizationType: String
    let fieldNote: String
    let top3: [Top3Candidate]

    enum CodingKeys: String, CodingKey {
        case isBirdSound = "is_bird_sound"
        case species
        case confidence
        case vocalizationType = "vocalization_type"
        case fieldNote = "field_note"
        case top3
    }
}

enum TourTargetID: String, CaseIterable {
    case bentoStats = "bento-stats"
    case feedToolbar = "feed-toolbar"
    case songCatcher = "song-catcher"
    case milestonePanel = "milestone-panel"
    case settingsPanel = "settings-panel"
    case captureAction = "btn-capture"
}

struct TourStep: Identifiable {
    let id: Int
    let tab: AppTab
    let target: TourTargetID
    let title: String
    let body: String

    static let allSteps: [TourStep] = [
        TourStep(
            id: 0,
            tab: .feed,
            target: .bentoStats,
            title: "Live Sanctuary Metrics & ≥ 85% Gate",
            body: "Track unique species, verified visits, and automatically blocked low-confidence or non-bird frames at a glance."
        ),
        TourStep(
            id: 1,
            tab: .feed,
            target: .feedToolbar,
            title: "Search & Filter Your Visits",
            body: "Filter sightings by Favorites, Photos, Bird Songs, or species, and tap any bird card below to inspect Top-3 AI scores and add journal notes."
        ),
        TourStep(
            id: 2,
            tab: .listen,
            target: .songCatcher,
            title: "Catch Bird Songs On The Go",
            body: "Record wild bird songs anywhere — even without Wi-Fi! On-device acoustic detection identifies calls and adds them straight to your Life List."
        ),
        TourStep(
            id: 3,
            tab: .lifelist,
            target: .milestonePanel,
            title: "Life List Milestones & Badges",
            body: "Unlock backyard ornithology badges (both Seen & Heard!), watch your species progress grow, and view 24-hour peak visiting hours."
        ),
        TourStep(
            id: 4,
            tab: .settings,
            target: .settingsPanel,
            title: "AI Gate, Day/Night Cycle & LAN Control",
            body: "Tune the 85% match gate, switch Day/Night schedule, pair your feeder over Bluetooth, and control ONLY your paired devices on your home Wi-Fi."
        ),
        TourStep(
            id: 5,
            tab: .feed,
            target: .captureAction,
            title: "Capture & Explore the 3D Bird Feeder",
            body: "Tap the 🐦 icon anytime to inspect the interactive 3D feeder & bird model, or tap Snap to pull a live frame from your paired home feeder!"
        )
    ]
}

enum SampleData {
    static func makeSamples() -> [Sighting] {
        let now = Date().timeIntervalSince1970
        return [
            Sighting(
                id: "sample-cardinal",
                deviceId: "feeder-01",
                timestamp: now - 1800,
                imagePath: "bundle://cardinal",
                triggerReason: "bird_perch",
                distanceMm: 218,
                classifierSpecies: "Cardinalis cardinalis",
                classifierConfidence: 0.94,
                top3Json: #"[{"species":"Northern Cardinal","confidence":0.94},{"species":"Pyrrhuloxia","confidence":0.03},{"species":"Scarlet Tanager","confidence":0.01}]"#,
                verifiedSpecies: "Northern Cardinal",
                isBird: true,
                plumageNotes: "Adult male in vivid crimson breeding plumage with jet-black facial mask.",
                behavior: "Cracking black-oil sunflower seeds on the ribbed perch",
                fieldNote: "Male Northern Cardinals defend feeding territories year-round and often arrive right at sunrise.",
                favorite: true,
                mediaType: .photo,
                isSample: true
            ),
            Sighting(
                id: "sample-chickadee",
                deviceId: "feeder-01",
                timestamp: now - 7200,
                imagePath: "bundle://chickadee",
                triggerReason: "bird_perch",
                distanceMm: 210,
                classifierSpecies: "Poecile atricapillus",
                classifierConfidence: 0.91,
                top3Json: #"[{"species":"Black-capped Chickadee","confidence":0.91},{"species":"Carolina Chickadee","confidence":0.06},{"species":"Tufted Titmouse","confidence":0.02}]"#,
                verifiedSpecies: "Black-capped Chickadee",
                isBird: true,
                plumageNotes: "Crisp black cap and bib with bright white cheek patches.",
                behavior: "Grabbing a single sunflower seed to cache on a nearby branch",
                fieldNote: "Chickadees remember thousands of hidden seed caches across winter.",
                favorite: false,
                mediaType: .photo,
                isSample: true
            ),
            Sighting(
                id: "sample-goldfinch",
                deviceId: "feeder-01",
                timestamp: now - 14400,
                imagePath: "bundle://goldfinch",
                triggerReason: "bird_perch",
                distanceMm: 224,
                classifierSpecies: "Spinus tristis",
                classifierConfidence: 0.89,
                top3Json: #"[{"species":"American Goldfinch","confidence":0.89},{"species":"Lesser Goldfinch","confidence":0.05},{"species":"Yellow Warbler","confidence":0.02}]"#,
                verifiedSpecies: "American Goldfinch",
                isBird: true,
                plumageNotes: "Bright lemon-yellow body with contrasting black cap and white wingbars.",
                behavior: "Perching calmly in warm morning sun",
                fieldNote: "Strict seed eaters that molt twice a year — turning brilliant gold in spring.",
                favorite: true,
                mediaType: .photo,
                isSample: true
            )
        ]
    }
}
