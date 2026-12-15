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

/// Centralized Prod / Dev / App Feature Flags.
/// Enforces that Dev-only capabilities (like USB-C Bench Snap) are strictly OFF in Release/Prod builds
/// and cleanly separated when running in Xcode Debug / Dev mode.
@MainActor
final class FeatureFlagStore: ObservableObject {
    private static let overridesKey = "avianlens_dev_flag_overrides_v1"

    #if DEBUG
    let isDebugAppBuild: Bool = true
    #else
    let isDebugAppBuild: Bool = false
    #endif

    @Published var serverEnv: String = "prod"
    @Published var usbSnapBench: Bool = false
    @Published var phoneCameraCapture: Bool = true
    @Published var birdSongCatcher: Bool = true
    @Published var googleSSOAuth: Bool = true
    @Published var lanOnlyFeederControl: Bool = true
    @Published var showcase3DModel: Bool = true
    @Published var sampleShowcaseMode: Bool = true

    /// Dev-only local overrides (ignored in Release/Prod builds!)
    @Published var devOverrides: [String: Bool] = [:]

    init() {
        #if DEBUG
        if let saved = UserDefaults.standard.dictionary(forKey: Self.overridesKey) as? [String: Bool] {
            self.devOverrides = saved
        }
        // In Xcode Debug builds, USB Bench Snap starts enabled so you can test ESP32 USB Snap while iPhone is connected!
        self.usbSnapBench = devOverrides["usb_snap_bench"] ?? true
        #else
        // Production / Release builds strictly disable Dev USB Bench Snap
        self.usbSnapBench = false
        #endif
        applyOverridesIfDebug()
    }

    func syncFromServer(baseURL: String) async {
        guard let url = URL(string: "\(baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")))/api/v1/flags?surface=app") else {
            return
        }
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

            #if DEBUG
            self.usbSnapBench = payload.flags["usb_snap_bench"] ?? (payload.isDev ? true : false)
            #else
            // Release builds NEVER enable USB Bench Snap in Production
            self.usbSnapBench = false
            #endif
            applyOverridesIfDebug()
        } catch {
            // Keep safe local defaults when offline
        }
    }

    func setDevOverride(_ key: String, enabled: Bool) {
        guard isDebugAppBuild else { return }
        devOverrides[key] = enabled
        UserDefaults.standard.set(devOverrides, forKey: Self.overridesKey)
        applyOverridesIfDebug()
    }

    func clearDevOverrides() {
        guard isDebugAppBuild else { return }
        devOverrides = [:]
        UserDefaults.standard.removeObject(forKey: Self.overridesKey)
        usbSnapBench = true
        phoneCameraCapture = true
        birdSongCatcher = true
        googleSSOAuth = true
        lanOnlyFeederControl = true
        showcase3DModel = true
        sampleShowcaseMode = true
    }

    private func applyOverridesIfDebug() {
        guard isDebugAppBuild else {
            usbSnapBench = false
            return
        }
        if let v = devOverrides["usb_snap_bench"] { usbSnapBench = v }
        if let v = devOverrides["phone_camera_capture"] { phoneCameraCapture = v }
        if let v = devOverrides["bird_song_catcher"] { birdSongCatcher = v }
        if let v = devOverrides["google_sso_auth"] { googleSSOAuth = v }
        if let v = devOverrides["lan_only_feeder_control"] { lanOnlyFeederControl = v }
        if let v = devOverrides["showcase_3d_model"] { showcase3DModel = v }
        if let v = devOverrides["sample_showcase_mode"] { sampleShowcaseMode = v }
    }
}
