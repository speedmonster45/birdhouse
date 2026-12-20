import Foundation
import Combine

struct FeatureFlagsPayload: Decodable {
    let env: String
    let isProd: Bool
    let isDev: Bool
    let flags: [String: Bool]

    enum CodingKeys: String, CodingKey {
        case env, flags
        case isProd = "is_prod"
        case isDev = "is_dev"
    }
}

struct ExperimentsAssignPayload: Decodable {
    let env: String?
    let isDev: Bool?
    let visitorId: String?
    let variants: [String: String]?

    enum CodingKeys: String, CodingKey {
        case env, variants
        case isDev = "is_dev"
        case visitorId = "visitor_id"
    }
}

struct ExperimentVariantBucket: Decodable {
    let events: Int
    let uniqueVisitors: Int?

    enum CodingKeys: String, CodingKey {
        case events
        case uniqueVisitors = "unique_visitors"
    }
}

struct ExperimentsSummaryPayload: Decodable {
    let env: String?
    let totalEvents: Int?
    let experiments: [String: [String: ExperimentVariantBucket]]?

    enum CodingKeys: String, CodingKey {
        case env, experiments
        case totalEvents = "total_events"
    }
}

struct SpeciesRarityInfo {
    let tier: String
    let xp: Int
    let icon: String
}

struct SpeciesCompareInfo {
    let lookAlike: String
    let tip: String
    let marks: [String]
}

enum DevFieldGuideHelper {
    static func rarity(for speciesName: String) -> SpeciesRarityInfo {
        let s = speciesName.lowercased()
        if s.contains("tanager") || s.contains("bunting") || s.contains("oriole") || s.contains("grosbeak") {
            return SpeciesRarityInfo(tier: "Rare Visitor", xp: 150, icon: "✨")
        }
        if s.contains("goldfinch") || s.contains("bluebird") || s.contains("woodpecker") || s.contains("nuthatch") {
            return SpeciesRarityInfo(tier: "Uncommon", xp: 85, icon: "🌟")
        }
        return SpeciesRarityInfo(tier: "Yard Regular", xp: 40, icon: "🌿")
    }

    static func compareInfo(for speciesName: String) -> SpeciesCompareInfo {
        let s = speciesName.lowercased()
        if s.contains("cardinal") {
            return SpeciesCompareInfo(
                lookAlike: "Pyrrhuloxia / Scarlet Tanager",
                tip: "Look for the thick conical coral-red bill, crisp black facial mask, and tall pointed crest (Tanagers lack a crest and have black wings).",
                marks: [
                    "Thick conical coral-red seed bill",
                    "Distinct black facial mask around bill",
                    "Pointed crimson head crest"
                ]
            )
        }
        if s.contains("chickadee") {
            return SpeciesCompareInfo(
                lookAlike: "Carolina Chickadee / Tufted Titmouse",
                tip: "Bright snow-white cheeks framed by a solid black cap and bib, with clean pale wing-feather edgings.",
                marks: [
                    "Solid jet-black cap & throat bib",
                    "Bright snow-white cheek patches",
                    "Pale white edging on secondary wing feathers"
                ]
            )
        }
        if s.contains("goldfinch") {
            return SpeciesCompareInfo(
                lookAlike: "Yellow Warbler / Pine Siskin",
                tip: "Conical pinkish-orange seed bill paired with jet-black wings and crisp white wingbars.",
                marks: [
                    "Short conical finch seed bill",
                    "Black forehead cap & dark wings",
                    "Crisp white wingbars"
                ]
            )
        }
        return SpeciesCompareInfo(
            lookAlike: "Regional Backyard Songbirds",
            tip: "Compare bill shape (conical seed-eater vs slender insectivore), wingbars, and eye-ring contrast.",
            marks: [
                "Bill shape matches species diet",
                "Distinctive head / crown pattern",
                "Wingbar or tail feather markings visible"
            ]
        )
    }
}

/// Centralized Prod / Dev / App Feature Flags + A/B Experiment Manager.
/// Keeps shipped consumer features (Biome Themes, Bird Schedules, Activity Forecast,
/// Rarity Badges, Look-Alike Compare, Watch Styles, 3D CAD Blueprint) enabled in
/// Production/Release builds while gating strictly Dev-only tools (USB-C Bench Snap,
/// Dev A/B Switchboard) behind `#if DEBUG` so App Review never sees internal Dev UI.
@MainActor
final class FeatureFlagStore: ObservableObject {
    private static let overridesKey = "avianlens_dev_flag_overrides_v2"
    private static let variantOverridesKey = "avianlens_dev_ab_variants_v1"
    private static let visitorIdKey = "avianlens_ab_visitor_id_v1"

    #if DEV_APP
    let isDebugAppBuild: Bool = true
    #else
    let isDebugAppBuild: Bool = false
    #endif

    /// Retained for source compatibility; NEVER used to expose Dev UI because
    /// Apple App Review also runs with a `sandboxReceipt`.
    let isTestFlightBuild: Bool = false

    /// Strictly `#if DEV_APP` only — guaranteed `false` in the Production `AvianLens` scheme,
    /// TestFlight, and App Store builds. Only the dedicated `AvianLensDev` scheme enables dev tools.
    var isDevOrBetaBuild: Bool {
        AppEnvironment.isDevApp
    }

    @Published var serverEnv: String = "prod"
    @Published var lastSyncedBaseURL: String = ""

    // Strictly Dev-Only Flags (OFF in Release/Prod, ON in `#if DEBUG`)
    @Published var usbSnapBench: Bool = false
    @Published var devABSwitchboard: Bool = false

    // Core Prod/App Flags
    @Published var phoneCameraCapture: Bool = true
    @Published var birdSongCatcher: Bool = true
    @Published var googleSSOAuth: Bool = true
    @Published var lanOnlyFeederControl: Bool = true
    @Published var showcase3DModel: Bool = true
    @Published var sampleShowcaseMode: Bool = true
    @Published var controlCenterScanner: Bool = true

    // Graduated Consumer Feature Flags (ON by default in Production/Release & Debug)
    @Published var devActivityForecast: Bool = true
    @Published var devRarityBadges: Bool = true
    @Published var devSpeciesCompare: Bool = true
    @Published var devCadBlueprint: Bool = true
    @Published var devBiomeThemes: Bool = true
    @Published var devWatchStyles: Bool = true
    @Published var devBirdSchedules: Bool = true

    // A/B Testing State
    @Published var visitorId: String = ""
    @Published var variants: [String: String] = [
        "confidence_display": "A",
        "feed_layout": "A",
        "forecast_card_style": "A",
        "rarity_badge_style": "A",
        "compare_layout": "A",
        "cad_default_view": "A",
        "biome_theme_badge": "A",
        "watch_default_style": "A",
        "schedule_card_style": "A"
    ]
    @Published var localEventCounts: [String: Int] = [:]

    /// Dev-only local overrides (ignored in Release/Prod builds!)
    @Published var devOverrides: [String: Bool] = [:]

    init() {
        if let savedVisitor = UserDefaults.standard.string(forKey: Self.visitorIdKey), !savedVisitor.isEmpty {
            self.visitorId = savedVisitor
        } else {
            let created = "ios-\(UUID().uuidString.prefix(12).lowercased())"
            UserDefaults.standard.set(created, forKey: Self.visitorIdKey)
            self.visitorId = created
        }

        #if DEV_APP
        if let saved = UserDefaults.standard.dictionary(forKey: Self.overridesKey) as? [String: Bool] {
            self.devOverrides = saved
        }
        if let savedVars = UserDefaults.standard.dictionary(forKey: Self.variantOverridesKey) as? [String: String] {
            for (k, v) in savedVars {
                self.variants[k] = v
            }
        }
        self.usbSnapBench = devOverrides["usb_snap_bench"] ?? true
        self.devABSwitchboard = devOverrides["dev_ab_switchboard"] ?? true
        self.devActivityForecast = devOverrides["dev_activity_forecast"] ?? true
        self.devRarityBadges = devOverrides["dev_rarity_badges"] ?? true
        self.devSpeciesCompare = devOverrides["dev_species_compare"] ?? true
        self.devCadBlueprint = devOverrides["dev_cad_blueprint"] ?? true
        self.devBiomeThemes = devOverrides["dev_biome_themes"] ?? true
        self.devWatchStyles = devOverrides["dev_watch_styles"] ?? true
        self.devBirdSchedules = devOverrides["dev_bird_schedules"] ?? true
        #else
        self.usbSnapBench = false
        self.devABSwitchboard = false
        self.devActivityForecast = true
        self.devRarityBadges = true
        self.devSpeciesCompare = true
        self.devCadBlueprint = true
        self.devBiomeThemes = true
        self.devWatchStyles = true
        self.devBirdSchedules = true
        #endif
        applyOverridesIfDebug()
    }

    func variant(for key: String) -> String {
        variants[key] ?? "A"
    }

    func flipDevVariant(_ key: String) {
        guard isDevOrBetaBuild else { return }
        let next = (variants[key] == "A") ? "B" : "A"
        variants[key] = next
        UserDefaults.standard.set(variants, forKey: Self.variantOverridesKey)
        trackEvent(experiment: key, eventName: "variant_switched")
    }

    func syncFromServer(baseURL: String) async {
        let cleanBase = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !cleanBase.isEmpty {
            self.lastSyncedBaseURL = cleanBase
        }
        guard let url = URL(string: "\(cleanBase)/api/v1/flags?surface=app") else { return }
        do {
            let (data, resp) = try await URLSession.shared.data(from: url)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return }
            let payload = try JSONDecoder().decode(FeatureFlagsPayload.self, from: data)
            self.serverEnv = payload.env
            self.phoneCameraCapture = payload.flags["phone_camera_capture"] ?? true
            self.birdSongCatcher = payload.flags["bird_song_catcher"] ?? true
            self.googleSSOAuth = payload.flags["google_sso_auth"] ?? true
            self.lanOnlyFeederControl = payload.flags["lan_only_feeder_control"] ?? true
            self.showcase3DModel = payload.flags["showcase_3d_model"] ?? true
            self.sampleShowcaseMode = payload.flags["sample_showcase_mode"] ?? true
            self.controlCenterScanner = payload.flags["control_center_scanner"] ?? true

            #if DEV_APP
            self.usbSnapBench = payload.flags["usb_snap_bench"] ?? true
            self.devABSwitchboard = payload.flags["dev_ab_switcher"] ?? true
            if payload.isDev {
                self.devActivityForecast = payload.flags["dev_activity_forecast"] ?? true
                self.devRarityBadges = payload.flags["dev_rarity_badges"] ?? true
                self.devSpeciesCompare = payload.flags["dev_species_compare"] ?? true
                self.devCadBlueprint = payload.flags["dev_cad_blueprint"] ?? true
                self.devBiomeThemes = payload.flags["dev_biome_themes"] ?? true
                self.devWatchStyles = payload.flags["dev_watch_styles"] ?? true
                self.devBirdSchedules = payload.flags["dev_bird_schedules"] ?? true
            } else {
                self.devActivityForecast = true
                self.devRarityBadges = true
                self.devSpeciesCompare = true
                self.devCadBlueprint = true
                self.devBiomeThemes = true
                self.devWatchStyles = true
                self.devBirdSchedules = true
            }
            #else
            // Release/Prod: strictly keep internal Dev tools OFF and graduated consumer features ON.
            self.usbSnapBench = false
            self.devABSwitchboard = false
            self.devActivityForecast = true
            self.devRarityBadges = true
            self.devSpeciesCompare = true
            self.devCadBlueprint = true
            self.devBiomeThemes = true
            self.devWatchStyles = true
            self.devBirdSchedules = true
            #endif
            applyOverridesIfDebug()
        } catch {
            // Keep safe local defaults when offline
        }

        // Also sync A/B experiment assignments from server (preserving local Debug/TestFlight flips if saved)
        guard let expURL = URL(string: "\(cleanBase)/api/v1/experiments?visitor_id=\(visitorId)") else { return }
        do {
            let (data, resp) = try await URLSession.shared.data(from: expURL)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return }
            let payload = try JSONDecoder().decode(ExperimentsAssignPayload.self, from: data)
            if let assigned = payload.variants {
                let localSaved = UserDefaults.standard.dictionary(forKey: Self.variantOverridesKey) as? [String: String] ?? [:]
                for (k, v) in assigned {
                    if isDevOrBetaBuild {
                        if localSaved[k] == nil {
                            self.variants[k] = v
                        }
                    } else {
                        self.variants[k] = v
                    }
                }
            }
        } catch {}
    }

    func trackEvent(experiment: String, eventName: String, baseURL: String? = nil) {
        let currentVariant = variant(for: experiment)
        let bucketKey = "\(experiment):\(currentVariant)"
        localEventCounts[bucketKey, default: 0] += 1

        let targetBase = (baseURL ?? lastSyncedBaseURL).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !targetBase.isEmpty, let url = URL(string: "\(targetBase)/api/v1/experiments/event") else { return }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: String] = [
            "visitor_id": visitorId,
            "experiment": experiment,
            "variant": currentVariant,
            "event_name": eventName
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        Task.detached {
            _ = try? await URLSession.shared.data(for: req)
        }
    }

    func fetchExperimentsSummary(baseURL: String? = nil) async -> ExperimentsSummaryPayload? {
        let targetBase = (baseURL ?? lastSyncedBaseURL).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !targetBase.isEmpty, let url = URL(string: "\(targetBase)/api/v1/experiments/summary") else { return nil }
        do {
            let (data, resp) = try await URLSession.shared.data(from: url)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            return try JSONDecoder().decode(ExperimentsSummaryPayload.self, from: data)
        } catch {
            return nil
        }
    }

    func setDevOverride(_ key: String, enabled: Bool) {
        guard isDevOrBetaBuild else { return }
        if key == "usb_snap_bench" && !isDebugAppBuild { return }
        devOverrides[key] = enabled
        UserDefaults.standard.set(devOverrides, forKey: Self.overridesKey)
        applyOverridesIfDebug()
    }

    func clearDevOverrides() {
        guard isDevOrBetaBuild else { return }
        devOverrides = [:]
        UserDefaults.standard.removeObject(forKey: Self.overridesKey)
        UserDefaults.standard.removeObject(forKey: Self.variantOverridesKey)
        usbSnapBench = isDebugAppBuild
        devABSwitchboard = isDebugAppBuild
        devActivityForecast = true
        devRarityBadges = true
        devSpeciesCompare = true
        devCadBlueprint = true
        devBiomeThemes = true
        devWatchStyles = true
        devBirdSchedules = true
        phoneCameraCapture = true
        birdSongCatcher = true
        googleSSOAuth = true
        lanOnlyFeederControl = true
        showcase3DModel = true
        sampleShowcaseMode = true
    }

    private func applyOverridesIfDebug() {
        #if DEV_APP
        if let v = devOverrides["usb_snap_bench"] { usbSnapBench = v }
        if let v = devOverrides["dev_ab_switchboard"] { devABSwitchboard = v }
        if let v = devOverrides["dev_activity_forecast"] { devActivityForecast = v }
        if let v = devOverrides["dev_rarity_badges"] { devRarityBadges = v }
        if let v = devOverrides["dev_species_compare"] { devSpeciesCompare = v }
        if let v = devOverrides["dev_cad_blueprint"] { devCadBlueprint = v }
        if let v = devOverrides["dev_biome_themes"] { devBiomeThemes = v }
        if let v = devOverrides["dev_watch_styles"] { devWatchStyles = v }
        if let v = devOverrides["dev_bird_schedules"] { devBirdSchedules = v }
        if let v = devOverrides["phone_camera_capture"] { phoneCameraCapture = v }
        if let v = devOverrides["bird_song_catcher"] { birdSongCatcher = v }
        if let v = devOverrides["google_sso_auth"] { googleSSOAuth = v }
        if let v = devOverrides["lan_only_feeder_control"] { lanOnlyFeederControl = v }
        if let v = devOverrides["showcase_3d_model"] { showcase3DModel = v }
        if let v = devOverrides["sample_showcase_mode"] { sampleShowcaseMode = v }
        #else
        usbSnapBench = false
        devABSwitchboard = false
        devActivityForecast = true
        devRarityBadges = true
        devSpeciesCompare = true
        devCadBlueprint = true
        devBiomeThemes = true
        devWatchStyles = true
        devBirdSchedules = true
        #endif
    }
}
