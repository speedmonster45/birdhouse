import Foundation

struct USBSnapResponse: Decodable {
    let status: String
    let accepted: Bool
    let sightingId: String?
    let threshold: Double?
    let species: String?
    let confidence: Double?
    let previewUrl: String?
    let message: String?

    enum CodingKeys: String, CodingKey {
        case status, accepted, threshold, species, confidence, message
        case sightingId = "sighting_id"
        case previewUrl = "preview_url"
    }
}

struct AudioSightingUploadResponse: Decodable {
    let status: String
    let sightingId: String
    let species: String
    let confidence: Double
    let audioPath: String

    enum CodingKeys: String, CodingKey {
        case status, species, confidence
        case sightingId = "sighting_id"
        case audioPath = "audio_path"
    }
}

struct MobilePhotoUploadResponse: Decodable {
    let status: String
    let accepted: Bool
    let sightingId: String
    let species: String
    let confidence: Double
    let top3: [Top3Candidate]?
    let fieldNote: String?
    let imagePath: String?
    let previewUrl: String?
    let message: String?

    enum CodingKeys: String, CodingKey {
        case status, accepted, species, confidence, top3, message
        case sightingId = "sighting_id"
        case fieldNote = "field_note"
        case imagePath = "image_path"
        case previewUrl = "preview_url"
    }
}

struct DevUSBPortsResponse: Decodable {
    let usbSnapEnabled: Bool
    let esp32Port: String
    let esp32Detected: Bool

    enum CodingKeys: String, CodingKey {
        case usbSnapEnabled = "usb_snap_enabled"
        case esp32Port = "esp32_port"
        case esp32Detected = "esp32_detected"
    }
}

final class AvianLensAPI {
    private let session: URLSession

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 8
        cfg.timeoutIntervalForResource = 20
        cfg.waitsForConnectivity = false
        self.session = URLSession(configuration: cfg)
    }

    private func localBaseURL(_ hubURL: String) throws -> URL {
        try LocalNetworkGuard.validateFeederHubURL(hubURL)
    }

    /// Fetches metadata (`device_id`, `api_url`, `rssi`, `live_feed`) from an ESP32-S3 on the local LAN (`GET http://<ip>/info`).
    func fetchLocalFeederInfo(cameraURL: URL) async throws -> LocalFeederInfoResponse {
        guard LocalNetworkGuard.isLocalNetworkHost(cameraURL.host ?? "") else {
            throw LocalNetworkError.nonLocalHostBlocked(cameraURL.host ?? "")
        }
        var req = URLRequest(url: cameraURL.appendingPathComponent("info"))
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.timeoutInterval = 4
        let (data, resp) = try await session.data(for: req)
        try checkHTTP(resp, data: data)
        return try JSONDecoder().decode(LocalFeederInfoResponse.self, from: data)
    }

    /// Fetches a live JPEG snapshot directly from an ESP32-S3 on the local LAN (`http://<ip>/snap`).
    func fetchLiveCameraSnapshot(cameraURL: URL) async throws -> Data {
        guard LocalNetworkGuard.isLocalNetworkHost(cameraURL.host ?? "") else {
            throw LocalNetworkError.nonLocalHostBlocked(cameraURL.host ?? "")
        }
        var comps = URLComponents(url: cameraURL.appendingPathComponent("snap"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "t", value: "\(Int(Date().timeIntervalSince1970 * 1000))")]
        var req = URLRequest(url: comps.url!)
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.timeoutInterval = 5
        let (data, resp) = try await session.data(for: req)
        try checkHTTP(resp, data: data)
        return data
    }

    /// Triggers the bench ESP32-S3 on the local LAN (`POST http://<ip>/upload`) to snap and upload to its configured backend.
    func triggerBenchCameraUpload(cameraURL: URL) async throws -> String {
        guard LocalNetworkGuard.isLocalNetworkHost(cameraURL.host ?? "") else {
            throw LocalNetworkError.nonLocalHostBlocked(cameraURL.host ?? "")
        }
        var req = URLRequest(url: cameraURL.appendingPathComponent("upload"))
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        let (data, resp) = try await session.data(for: req)
        try checkHTTP(resp, data: data)
        return String(data: data, encoding: .utf8) ?? "OK"
    }

    /// Triggers an immediate internet OTA firmware check on a LAN-reachable ESP32-S3 (`POST http://<ip>/ota-check`).
    func triggerLocalOtaCheck(cameraURL: URL) async throws -> String {
        guard LocalNetworkGuard.isLocalNetworkHost(cameraURL.host ?? "") else {
            throw LocalNetworkError.nonLocalHostBlocked(cameraURL.host ?? "")
        }
        var req = URLRequest(url: cameraURL.appendingPathComponent("ota-check"))
        req.httpMethod = "POST"
        req.timeoutInterval = 10
        let (data, resp) = try await session.data(for: req)
        try checkHTTP(resp, data: data)
        return String(data: data, encoding: .utf8) ?? "Checking for updates"
    }

    func fetchSightings(hubURL: String, limit: Int = 50) async throws -> [Sighting] {
        let base = try localBaseURL(hubURL)
        let url = base.appendingPathComponent("api/v1/sightings")
        var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "limit", value: "\(limit)")]
        let (data, resp) = try await session.data(from: comps.url!)
        try checkHTTP(resp, data: data)
        return try JSONDecoder().decode([Sighting].self, from: data)
    }

    func fetchAnalytics(hubURL: String, deviceId: String) async throws -> AnalyticsSummary {
        let base = try localBaseURL(hubURL)
        let url = base.appendingPathComponent("api/v1/analytics")
        var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "device_id", value: deviceId)]
        let (data, resp) = try await session.data(from: comps.url!)
        try checkHTTP(resp, data: data)
        return try JSONDecoder().decode(AnalyticsSummary.self, from: data)
    }

    func fetchFeederStatus(hubURL: String, deviceId: String) async throws -> FeederStatus {
        let base = try localBaseURL(hubURL)
        let url = base.appendingPathComponent("api/v1/feeder/status/\(deviceId)")
        let (data, resp) = try await session.data(from: url)
        try checkHTTP(resp, data: data)
        return try JSONDecoder().decode(FeederStatus.self, from: data)
    }

    func listLocalHubFeeders(hubURL: String, apiKey: String) async throws -> [FeederStatus] {
        let base = try localBaseURL(hubURL)
        var req = URLRequest(url: base.appendingPathComponent("api/v1/feeders"))
        req.setValue(apiKey, forHTTPHeaderField: "X-Api-Key")
        let (data, resp) = try await session.data(for: req)
        try checkHTTP(resp, data: data)
        return try JSONDecoder().decode([FeederStatus].self, from: data)
    }

    /// Strictly local-network & paired-device gated remote snapshot request
    func queueRemoteSnapshot(hubURL: URL, deviceId: String, apiKey: String) async throws {
        var req = URLRequest(url: hubURL.appendingPathComponent("api/v1/feeder/check/\(deviceId)"))
        req.httpMethod = "POST"
        req.setValue(apiKey, forHTTPHeaderField: "X-Api-Key")
        let (data, resp) = try await session.data(for: req)
        try checkHTTP(resp, data: data)
    }

    func triggerUSBSnap(hubURL: URL, deviceId: String, apiKey: String) async throws -> USBSnapResponse {
        var comps = URLComponents(url: hubURL.appendingPathComponent("api/v1/usb-snap"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "device_id", value: deviceId)]
        var req = URLRequest(url: comps.url!)
        req.httpMethod = "POST"
        req.setValue(apiKey, forHTTPHeaderField: "X-Api-Key")
        let (data, resp) = try await session.data(for: req)
        try checkHTTP(resp, data: data)
        return try JSONDecoder().decode(USBSnapResponse.self, from: data)
    }

    func fetchDevUSBPorts(hubURL: URL) async throws -> DevUSBPortsResponse {
        let req = URLRequest(url: hubURL.appendingPathComponent("api/v1/usb-ports"))
        let (data, resp) = try await session.data(for: req)
        try checkHTTP(resp, data: data)
        return try JSONDecoder().decode(DevUSBPortsResponse.self, from: data)
    }

    func uploadMobileBirdPhoto(
        baseURL: URL,
        jpegData: Data,
        species: String = "",
        userNotes: String = "",
        locationLabel: String = "iPhone Camera",
        force: Bool = false,
        bearerToken: String? = nil
    ) async throws -> MobilePhotoUploadResponse {
        var comps = URLComponents(url: baseURL.appendingPathComponent("api/v1/mobile/photo"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [
            URLQueryItem(name: "species", value: species),
            URLQueryItem(name: "user_notes", value: userNotes),
            URLQueryItem(name: "location_label", value: locationLabel),
            URLQueryItem(name: "force", value: force ? "true" : "false"),
            URLQueryItem(name: "device_id", value: "iphone-camera")
        ]
        var req = URLRequest(url: comps.url!)
        req.httpMethod = "POST"
        req.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        if let token = bearerToken, !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = jpegData
        let (data, resp) = try await session.data(for: req)
        try checkHTTP(resp, data: data)
        return try JSONDecoder().decode(MobilePhotoUploadResponse.self, from: data)
    }

    func promoteRejectedPreview(
        hubURL: URL,
        sightingId: String,
        species: String,
        confidence: Double,
        deviceId: String,
        apiKey: String? = nil,
        bearerToken: String? = nil
    ) async throws {
        var req = URLRequest(url: hubURL.appendingPathComponent("api/v1/sightings/promote"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let apiKey, !apiKey.isEmpty {
            req.setValue(apiKey, forHTTPHeaderField: "X-Api-Key")
        }
        if let bearerToken, !bearerToken.isEmpty {
            req.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        }
        let body: [String: Any] = [
            "sighting_id": sightingId,
            "species": species,
            "confidence": confidence,
            "device_id": deviceId
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await session.data(for: req)
        try checkHTTP(resp, data: data)
    }

    func updateFeederSettings(
        hubURL: URL,
        deviceId: String,
        apiKey: String,
        minConfidence: Double,
        countryIso3: String,
        admin1Region: String,
        cooldownSec: Int
    ) async throws {
        var req = URLRequest(url: hubURL.appendingPathComponent("api/v1/feeder/settings/\(deviceId)"))
        req.httpMethod = "PATCH"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(apiKey, forHTTPHeaderField: "X-Api-Key")
        let body: [String: Any] = [
            "min_confidence": minConfidence,
            "country_iso3": countryIso3,
            "admin1_region": admin1Region,
            "cooldown_sec": cooldownSec,
            "notify_squirrels": false
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await session.data(for: req)
        try checkHTTP(resp, data: data)
    }

    func patchSighting(
        hubURL: String,
        sightingId: String,
        species: String? = nil,
        favorite: Bool? = nil,
        userNotes: String? = nil,
        apiKey: String? = nil,
        bearerToken: String? = nil
    ) async throws {
        let base = try localBaseURL(hubURL)
        var req = URLRequest(url: base.appendingPathComponent("api/v1/sightings/\(sightingId)"))
        req.httpMethod = "PATCH"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let apiKey, !apiKey.isEmpty {
            req.setValue(apiKey, forHTTPHeaderField: "X-Api-Key")
        }
        if let bearerToken, !bearerToken.isEmpty {
            req.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        }
        var body: [String: Any] = [:]
        if let species { body["species"] = species }
        if let favorite { body["favorite"] = favorite }
        if let userNotes { body["user_notes"] = userNotes }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await session.data(for: req)
        try checkHTTP(resp, data: data)
    }

    func deleteSighting(
        hubURL: String,
        sightingId: String,
        apiKey: String? = nil,
        bearerToken: String? = nil
    ) async throws {
        let base = try localBaseURL(hubURL)
        var req = URLRequest(url: base.appendingPathComponent("api/v1/sightings/\(sightingId)"))
        req.httpMethod = "DELETE"
        if let apiKey, !apiKey.isEmpty {
            req.setValue(apiKey, forHTTPHeaderField: "X-Api-Key")
        }
        if let bearerToken, !bearerToken.isEmpty {
            req.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        }
        let (data, resp) = try await session.data(for: req)
        try checkHTTP(resp, data: data)
    }

    // MARK: - Bird Audio Identification & Sync

    func identifyBirdAudio(hubURL: String, audioData: Data, hintSpecies: String, region: String) async throws -> AudioIdentificationResult {
        let base = try localBaseURL(hubURL)
        var comps = URLComponents(url: base.appendingPathComponent("api/v1/audio/identify"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [
            URLQueryItem(name: "hint_species", value: hintSpecies),
            URLQueryItem(name: "region", value: region)
        ]
        var req = URLRequest(url: comps.url!)
        req.httpMethod = "POST"
        req.setValue("audio/mp4", forHTTPHeaderField: "Content-Type")
        req.httpBody = audioData
        let (data, resp) = try await session.data(for: req)
        try checkHTTP(resp, data: data)
        return try JSONDecoder().decode(AudioIdentificationResult.self, from: data)
    }

    func uploadAudioSighting(
        hubURL: String,
        audioData: Data,
        species: String,
        confidence: Double,
        durationSec: Double,
        vocalizationType: String,
        fieldNote: String,
        userNotes: String,
        locationLabel: String
    ) async throws -> AudioSightingUploadResponse {
        let base = try localBaseURL(hubURL)
        var comps = URLComponents(url: base.appendingPathComponent("api/v1/audio/sightings"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [
            URLQueryItem(name: "species", value: species),
            URLQueryItem(name: "confidence", value: String(format: "%.3f", confidence)),
            URLQueryItem(name: "duration_sec", value: String(format: "%.2f", durationSec)),
            URLQueryItem(name: "vocalization_type", value: vocalizationType),
            URLQueryItem(name: "field_note", value: fieldNote),
            URLQueryItem(name: "user_notes", value: userNotes),
            URLQueryItem(name: "location_label", value: locationLabel)
        ]
        var req = URLRequest(url: comps.url!)
        req.httpMethod = "POST"
        req.setValue("audio/mp4", forHTTPHeaderField: "Content-Type")
        req.httpBody = audioData
        let (data, resp) = try await session.data(for: req)
        try checkHTTP(resp, data: data)
        return try JSONDecoder().decode(AudioSightingUploadResponse.self, from: data)
    }

    /// Distills raw ESP32 `/upload` / backend ingest responses (e.g. `"HTTP 200: {\"status\":\"ok\",...}"`)
    /// into clean, human-readable birding readouts with zero JSON or HTTP status decorators.
    nonisolated static func formatFriendlyUploadReadout(_ rawResponse: String) -> String {
        let trimmed = rawResponse.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Capture completed." }

        // Extract JSON body if prefixed with `HTTP 200: {...}`
        var jsonCandidate = trimmed
        if let braceIdx = trimmed.firstIndex(of: "{") {
            jsonCandidate = String(trimmed[braceIdx...])
        }

        if let data = jsonCandidate.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let summary = obj["summary"] as? String, !summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return summary.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if let message = obj["message"] as? String, !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return message.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let status = (obj["status"] as? String ?? "").lowercased()
            let species = (obj["species"] as? String ?? "Bird").trimmingCharacters(in: .whitespacesAndNewlines)
            let confPct: Int? = (obj["confidence"] as? Double).map { Int(($0 * 100.0).rounded()) }
            let gatePct: Int = (obj["threshold"] as? Double).map { Int(($0 * 100.0).rounded()) } ?? 85

            switch status {
            case "ok":
                if let pct = confPct {
                    return "\(species) (\(pct)% match) — Added to your Feed."
                }
                return "\(species) — Added to your Feed."
            case "rejected_non_bird":
                return "No bird confirmed — filtered out."
            case "rejected_low_confidence":
                if let pct = confPct {
                    return "Filtered out — top guess \(species) (\(pct)%) is below the \(gatePct)% gate."
                }
                return "Filtered out — confidence below the \(gatePct)% gate."
            default:
                if let detail = obj["detail"] as? String, !detail.isEmpty {
                    return detail
                }
            }
        }

        // Strip bare `HTTP 200:` prefix if plain text
        if trimmed.lowercased().hasPrefix("http ") {
            if let colon = trimmed.firstIndex(of: ":") {
                let after = trimmed[trimmed.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
                if !after.isEmpty && !after.hasPrefix("{") {
                    return after
                }
            }
            if trimmed.contains("401") || trimmed.contains("403") {
                return "Feeder API key wasn't accepted by the cloud hub. Re-pair or verify your API key."
            }
            if trimmed.contains("500") || trimmed.contains("502") || trimmed.contains("503") {
                return "Cloud hub is waking up — please try again in a few seconds."
            }
        }

        return trimmed
    }

    /// Converts backend snake_case trigger codes into clean user-facing labels.
    nonisolated static func friendlyTriggerLabel(_ rawTrigger: String) -> String {
        switch rawTrigger.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "bird_perch": return "Feeder Perch"
        case "manual_check": return "Live Check-In"
        case "phone_camera": return "iPhone Photo"
        case "audio_catch": return "Bird Song Catch"
        case "boot_test": return "Feeder Check-In"
        case "usb_bench": return "Bench Capture"
        case "": return "Feeder Capture"
        default:
            return rawTrigger
                .replacingOccurrences(of: "_", with: " ")
                .capitalized
        }
    }

    private func checkHTTP(_ resp: URLResponse, data: Data) throws {
        guard let http = resp as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            let parsedDetail = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["detail"] as? String
            let friendly: String
            if let detail = parsedDetail, !detail.isEmpty {
                friendly = detail
            } else if http.statusCode == 401 || http.statusCode == 403 {
                friendly = "Authorization required — please check your sign-in or feeder key."
            } else if http.statusCode == 404 {
                friendly = "That resource could not be found on the hub."
            } else if http.statusCode >= 500 {
                friendly = "Service is temporarily unavailable — please try again shortly."
            } else {
                friendly = "Request could not be completed (status \(http.statusCode))."
            }
            throw NSError(domain: "AvianLensAPI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: friendly])
        }
    }
}
