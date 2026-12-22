import Foundation
import Network
import Combine

enum LocalNetworkError: LocalizedError {
    case notOnWiFi
    case nonLocalHostBlocked(String)
    case deviceNotPaired(String)
    case invalidURL

    var errorDescription: String? {
        switch self {
        case .notOnWiFi:
            return "Connect to your home Wi-Fi network to remote-control your paired feeder. On-the-go Bird Song Catching still works offline!"
        case .nonLocalHostBlocked(let host):
            return "Blocked '\(host)': AvianLens strictly restricts camera & feeder remote control to private local-network addresses (e.g. avianlens.local or 192.168.x.x)."
        case .deviceNotPaired(let devId):
            return "Feeder '\(devId)' is not in your Paired Devices list. Pair it first over Bluetooth LE or on your home Wi-Fi to authorize remote control."
        case .invalidURL:
            return "Invalid local hub URL."
        }
    }
}

@MainActor
final class LocalNetworkGuard: ObservableObject {
    private static let pairedKey = "avianlens_paired_feeders_v1"
    private static let activeIdKey = "avianlens_active_feeder_id_v1"
    private static let benchCameraIPKey = "avianlens_bench_camera_ip_v1"

    /// Official AvianLens HTTPS cloud hosts allowed for paired feeder telemetry & sightings
    /// (in addition to private RFC-1918 / `.local` home hubs). Arbitrary third-party public URLs remain blocked.
    nonisolated static let officialCloudHosts: Set<String> = [
        "avianlens-prod.onrender.com",
        "avianlens-dev.onrender.com"
    ]
    nonisolated static var defaultCloudHubURL: String {
        AppEnvironment.defaultCloudURL
    }

    @Published private(set) var isOnWiFi: Bool = false
    @Published private(set) var isConnected: Bool = false
    @Published private(set) var connectionSummary: String = "Checking network..."
    @Published private(set) var discoveredHubs: [DiscoveredLocalHub] = []
    @Published private(set) var discoveredFeeders: [DiscoveredFeederOnLAN] = []
    @Published private(set) var isScanningLAN: Bool = false

    @Published var pairedFeeders: [PairedFeeder] = [] {
        didSet { persistPairedFeeders() }
    }
    @Published var activeFeederId: String = "" {
        didSet { UserDefaults.standard.set(activeFeederId, forKey: Self.activeIdKey) }
    }
    @Published var lastBenchCameraIP: String = "" {
        didSet { UserDefaults.standard.set(lastBenchCameraIP, forKey: Self.benchCameraIPKey) }
    }

    var activeFeeder: PairedFeeder? {
        pairedFeeders.first(where: { $0.id == activeFeederId }) ?? pairedFeeders.first
    }

    var activeHubURL: String {
        activeFeeder?.hubURL ?? ""
    }

    var activeDeviceId: String {
        activeFeeder?.deviceId ?? ""
    }

    var activeApiKey: String {
        guard let f = activeFeeder else { return "" }
        return KeychainHelper.read(for: f.id) ?? ""
    }

    /// Preferred live camera feed for Home Screen & camera hone-in (v1.6.0):
    /// Prioritizes network/cloud-connected feeders over local-only ones, and first favorited over first in list.
    /// Raw local IP fallback without a paired feeder is restricted to the Dev app build.
    var preferredLiveFeed: PreferredLiveCameraFeed? {
        Self.resolvePreferredLiveFeed(
            paired: pairedFeeders,
            discovered: discoveredFeeders,
            fallbackCameraIP: lastBenchCameraIP,
            isDevBuild: AppEnvironment.isDevApp
        )
    }

    /// Pure deterministic camera feed selection helper (v1.6.0).
    /// Priority:
    /// 1) First favorited network/cloud-connected feeder -> first favorited local feeder
    /// 2) First network/cloud-connected paired feeder -> first local paired feeder
    /// 3) First LAN-discovered feeder
    /// 4) Raw local IP fallback (Dev build only)
    nonisolated static func resolvePreferredLiveFeed(
        paired: [PairedFeeder],
        discovered: [DiscoveredFeederOnLAN],
        fallbackCameraIP: String,
        isDevBuild: Bool = false
    ) -> PreferredLiveCameraFeed? {
        let cleanFallback = fallbackCameraIP.trimmingCharacters(in: .whitespacesAndNewlines)
        let validFallback = isLocalNetworkHost(cleanFallback) ? cleanFallback : ""

        let favorites = paired.filter { $0.isFavorite }
        let chosen: PairedFeeder?
        if !favorites.isEmpty {
            chosen = favorites.first(where: { isOfficialAvianLensCloudURL($0.hubURL) }) ?? favorites.first
        } else if !paired.isEmpty {
            chosen = paired.first(where: { isOfficialAvianLensCloudURL($0.hubURL) }) ?? paired.first
        } else {
            chosen = nil
        }

        if let chosen {
            let discoveredHost = discovered.first(where: {
                $0.deviceId.caseInsensitiveCompare(chosen.deviceId) == .orderedSame
            })?.host
            let savedLocal = (chosen.lastVerifiedLocalIP ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let validSaved = isLocalNetworkHost(savedLocal) ? savedLocal : ""
            let singleDiscovered = discovered.count == 1 ? discovered[0].host : ""

            let resolvedHost: String
            if let d = discoveredHost, isLocalNetworkHost(d) {
                resolvedHost = d
            } else if !validSaved.isEmpty {
                resolvedHost = validSaved
            } else if !singleDiscovered.isEmpty && isLocalNetworkHost(singleDiscovered) {
                resolvedHost = singleDiscovered
            } else if paired.count == 1 && !validFallback.isEmpty {
                resolvedHost = validFallback
            } else {
                resolvedHost = ""
            }

            return PreferredLiveCameraFeed(
                deviceId: chosen.deviceId,
                displayName: chosen.displayName,
                cameraHost: resolvedHost,
                isFavorite: chosen.isFavorite,
                pairedFeederId: chosen.id,
                isDiscoveredOnly: false
            )
        }

        if let firstDiscovered = discovered.first, isLocalNetworkHost(firstDiscovered.host) {
            return PreferredLiveCameraFeed(
                deviceId: firstDiscovered.deviceId,
                displayName: firstDiscovered.name,
                cameraHost: firstDiscovered.host,
                isFavorite: false,
                pairedFeederId: nil,
                isDiscoveredOnly: true
            )
        }

        if isDevBuild && !validFallback.isEmpty {
            return PreferredLiveCameraFeed(
                deviceId: "feeder-local",
                displayName: "Local Dev Camera",
                cameraHost: validFallback,
                isFavorite: false,
                pairedFeederId: nil,
                isDiscoveredOnly: true
            )
        }

        return nil
    }

    func localCameraHost(for feeder: PairedFeeder) -> String? {
        if let d = discoveredFeeders.first(where: {
            $0.deviceId.caseInsensitiveCompare(feeder.deviceId) == .orderedSame
        }), Self.isLocalNetworkHost(d.host) {
            return d.host
        }
        if let saved = feeder.lastVerifiedLocalIP, Self.isLocalNetworkHost(saved) {
            return saved
        }
        if pairedFeeders.count == 1 && Self.isLocalNetworkHost(lastBenchCameraIP) {
            return lastBenchCameraIP
        }
        return nil
    }

    private let pathMonitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "com.avianlens.netmonitor")
    private var bonjourBrowsers: [NWBrowser] = []
    private var activeResolvers: [String: NWConnection] = [:]
    private var discoveryStopTask: Task<Void, Never>?

    init() {
        loadPairedFeeders()
        startNetworkMonitor()
        // Intentionally do NOT call startLocalDiscovery() during init() so cold launch
        // never triggers the iOS Local Network OS permission prompt unprompted.
    }

    deinit {
        pathMonitor.cancel()
        discoveryStopTask?.cancel()
        for browser in bonjourBrowsers {
            browser.cancel()
        }
        for connection in activeResolvers.values {
            connection.cancel()
        }
    }

    // MARK: - Strict Local-Network-Only Policy Validation

    /// Returns true ONLY for private RFC1918 LAN IPs, link-local, mDNS `.local`, or loopback.
    /// Explicitly rejects all public WAN IPs and public internet hostnames so the app can NEVER
    /// remote-control cameras outside the user's own local Wi-Fi network.
    nonisolated static func isLocalNetworkHost(_ host: String) -> Bool {
        let h = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if h.isEmpty { return false }
        if h == "localhost" || h == "127.0.0.1" || h == "::1" { return true }
        if h.hasSuffix(".local") { return true }

        // Check IPv4 private / link-local / loopback ranges
        let octets = h.split(separator: ".").compactMap { Int($0) }
        if octets.count == 4, octets.allSatisfy({ (0...255).contains($0) }) {
            let a = octets[0], b = octets[1]
            if a == 10 { return true }                              // 10.0.0.0/8
            if a == 172 && (16...31).contains(b) { return true }    // 172.16.0.0/12
            if a == 192 && b == 168 { return true }                 // 192.168.0.0/16
            if a == 169 && b == 254 { return true }                 // 169.254.0.0/16 link-local
            if a == 127 { return true }                             // 127.0.0.0/8 loopback
            return false
        }

        // IPv6 link-local / unique-local (fe80:: / fc00:: / fd00::)
        let stripped = h.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if stripped.hasPrefix("fe80:") || stripped.hasPrefix("fc") || stripped.hasPrefix("fd") {
            return true
        }
        return false
    }

    nonisolated static func validateLocalHubURL(_ rawURL: String) throws -> URL {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        guard let url = URL(string: normalized),
              let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = url.host else {
            throw LocalNetworkError.invalidURL
        }
        guard isLocalNetworkHost(host) else {
            throw LocalNetworkError.nonLocalHostBlocked(host)
        }
        return url
    }

    /// Returns true ONLY for HTTPS URLs pointing to an official AvianLens cloud backend host.
    nonisolated static func isOfficialAvianLensCloudURL(_ rawURL: String) -> Bool {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        guard let url = URL(string: normalized),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased() else {
            return false
        }
        return officialCloudHosts.contains(host)
    }

    /// Validates a feeder backend URL: allows private local-network hubs OR official HTTPS AvianLens Cloud.
    /// Rejects all arbitrary public/third-party hosts and non-HTTPS cloud URLs.
    nonisolated static func validateFeederHubURL(_ rawURL: String) throws -> URL {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        guard let url = URL(string: normalized),
              let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = url.host else {
            throw LocalNetworkError.invalidURL
        }
        if isLocalNetworkHost(host) {
            return url
        }
        if scheme == "https" && officialCloudHosts.contains(host.lowercased()) {
            return url
        }
        throw LocalNetworkError.nonLocalHostBlocked(host)
    }

    /// Strictly validates a direct ESP32-S3 live camera preview IP/URL (private local Wi-Fi ONLY, never public/cloud).
    /// Accepts either a bare LAN IP (e.g. "192.168.86.153") or full local URL (e.g. "http://192.168.86.153").
    nonisolated static func validateLiveCameraPreviewURL(_ rawInput: String) throws -> URL {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw LocalNetworkError.invalidURL }
        let withScheme: String
        if trimmed.contains("://") {
            withScheme = trimmed
        } else {
            withScheme = "http://\(trimmed)"
        }
        return try validateLocalHubURL(withScheme)
    }

    /// Gatekeeper invoked before ANY remote feeder command (snapshot, settings update, USB snap).
    func authorizeRemoteControl(for deviceId: String, hubURL: String) throws -> (url: URL, apiKey: String) {
        let validURL = try Self.validateFeederHubURL(hubURL)
        let isOfficialCloud = Self.isOfficialAvianLensCloudURL(validURL.absoluteString)

        // Local hubs require Wi-Fi (or simulator loopback); official HTTPS cloud works on Wi-Fi or cellular
        let isLoopback = validURL.host == "localhost" || validURL.host == "127.0.0.1"
        if !isOfficialCloud && !isOnWiFi && !isLoopback {
            throw LocalNetworkError.notOnWiFi
        }

        // Must belong to user's explicitly paired feeder whitelist
        guard let match = pairedFeeders.first(where: {
            $0.deviceId.caseInsensitiveCompare(deviceId) == .orderedSame &&
            $0.hubURL.caseInsensitiveCompare(validURL.absoluteString) == .orderedSame
        }) else {
            throw LocalNetworkError.deviceNotPaired(deviceId)
        }

        let key = KeychainHelper.read(for: match.id) ?? ""
        return (validURL, key)
    }

    var activeUsesCloudHub: Bool {
        guard let feeder = activeFeeder else { return false }
        return Self.isOfficialAvianLensCloudURL(feeder.hubURL)
    }

    /// True whenever the active feeder can sync sightings & status (Wi-Fi OR Cellular for Cloud hubs; Wi-Fi for LAN hubs).
    var canSyncActiveFeeder: Bool {
        canRemoteControlActiveFeeder
    }

    var canRemoteControlActiveFeeder: Bool {
        guard let feeder = activeFeeder else { return false }
        guard let url = try? Self.validateFeederHubURL(feeder.hubURL) else { return false }
        if Self.isOfficialAvianLensCloudURL(url.absoluteString) {
            return isConnected
        }
        let isLoopback = url.host == "localhost" || url.host == "127.0.0.1"
        return isOnWiFi || isLoopback
    }

    // MARK: - Paired Device Registry

    func pairFeeder(
        deviceId: String,
        displayName: String,
        hubURL: String,
        apiKey: String,
        networkLabel: String = "Home Wi-Fi",
        verifiedLocalIP: String? = nil
    ) throws {
        let validURL = try Self.validateFeederHubURL(hubURL)
        let cleanDevId = deviceId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanDevId.isEmpty else { throw LocalNetworkError.invalidURL }
        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? cleanDevId
            : displayName.trimmingCharacters(in: .whitespacesAndNewlines)

        let existingFavorite = pairedFeeders.first(where: {
            $0.deviceId.caseInsensitiveCompare(cleanDevId) == .orderedSame &&
            $0.hubURL.caseInsensitiveCompare(validURL.absoluteString) == .orderedSame
        })?.isFavorite ?? false

        let effectiveLabel = Self.isOfficialAvianLensCloudURL(validURL.absoluteString)
            ? "AvianLens Cloud (HTTPS)"
            : networkLabel
        let explicitLocal = verifiedLocalIP?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedLocalIP: String?
        if let explicitLocal, Self.isLocalNetworkHost(explicitLocal) {
            resolvedLocalIP = explicitLocal
        } else if Self.isLocalNetworkHost(validURL.host ?? "") {
            resolvedLocalIP = validURL.host
        } else {
            resolvedLocalIP = nil
        }
        let entry = PairedFeeder(
            deviceId: cleanDevId,
            displayName: cleanName,
            hubURL: validURL.absoluteString,
            pairedAt: Date(),
            lastVerifiedLocalIP: resolvedLocalIP,
            networkLabel: effectiveLabel,
            isFavorite: existingFavorite
        )
        KeychainHelper.save(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: entry.id)

        if let idx = pairedFeeders.firstIndex(where: { $0.id == entry.id }) {
            var merged = entry
            if merged.lastVerifiedLocalIP == nil {
                merged.lastVerifiedLocalIP = pairedFeeders[idx].lastVerifiedLocalIP
            }
            pairedFeeders[idx] = merged
        } else {
            pairedFeeders.append(entry)
        }
        activeFeederId = entry.id
    }

    func toggleFavoriteFeeder(_ feeder: PairedFeeder) {
        guard let idx = pairedFeeders.firstIndex(where: { $0.id == feeder.id }) else { return }
        pairedFeeders[idx].isFavorite.toggle()
    }

    func toggleFavoriteFeeder(deviceId: String) {
        guard let idx = pairedFeeders.firstIndex(where: {
            $0.deviceId.caseInsensitiveCompare(deviceId) == .orderedSame
        }) else { return }
        pairedFeeders[idx].isFavorite.toggle()
    }

    func removePairedFeeder(_ feeder: PairedFeeder) {
        KeychainHelper.delete(for: feeder.id)
        pairedFeeders.removeAll { $0.id == feeder.id }
        if activeFeederId == feeder.id {
            activeFeederId = pairedFeeders.first?.id ?? ""
        }
    }

    func selectActiveFeeder(_ feeder: PairedFeeder) {
        activeFeederId = feeder.id
    }

    private func loadPairedFeeders() {
        if let data = UserDefaults.standard.data(forKey: Self.pairedKey),
           let decoded = try? JSONDecoder().decode([PairedFeeder].self, from: data) {
            self.pairedFeeders = decoded
        } else {
            // Fresh installs start with no pre-seeded feeders so cold launch never polls
            // a phantom `avianlens.local` hub or stores a hardcoded dev key.
            self.pairedFeeders = []
        }
        let savedActive = UserDefaults.standard.string(forKey: Self.activeIdKey) ?? ""
        if pairedFeeders.contains(where: { $0.id == savedActive }) {
            self.activeFeederId = savedActive
        } else {
            self.activeFeederId = pairedFeeders.first?.id ?? ""
        }
        self.lastBenchCameraIP = UserDefaults.standard.string(forKey: Self.benchCameraIPKey) ?? ""
    }

    private func persistPairedFeeders() {
        if let data = try? JSONEncoder().encode(pairedFeeders) {
            UserDefaults.standard.set(data, forKey: Self.pairedKey)
        }
    }

    // MARK: - Wi-Fi Path Monitor & Local Bonjour Discovery

    private func startNetworkMonitor() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let wifi = path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet)
            let cellular = path.usesInterfaceType(.cellular)
            let ok = path.status == .satisfied

            Task { @MainActor in
                guard let self else { return }
                self.isOnWiFi = wifi
                self.isConnected = ok
                if !ok {
                    self.connectionSummary = "Offline — On-the-Go Song Catching Active"
                } else if wifi {
                    self.connectionSummary = self.activeUsesCloudHub
                        ? "Wi-Fi & Cloud Connected (Live Feed + Anywhere Sync)"
                        : "Home Wi-Fi Connected (Paired Feeders Authorized)"
                } else if cellular {
                    self.connectionSummary = self.activeUsesCloudHub
                        ? "Cellular Connected — Viewing Birds from Anywhere"
                        : "Cellular — Cloud Sync Active (Home Wi-Fi for Live Stream)"
                } else {
                    self.connectionSummary = "Connected"
                }
            }
        }
        pathMonitor.start(queue: monitorQueue)
    }

    func stopLocalDiscovery() {
        discoveryStopTask?.cancel()
        discoveryStopTask = nil
        for browser in bonjourBrowsers {
            browser.cancel()
        }
        bonjourBrowsers.removeAll()
        for connection in activeResolvers.values {
            connection.cancel()
        }
        activeResolvers.removeAll()
        isScanningLAN = false
    }

    func connectDiscoveredFeeder(_ feeder: DiscoveredFeederOnLAN, apiKey: String = "") throws {
        lastBenchCameraIP = feeder.host
        let targetHub = (try? Self.validateFeederHubURL(feeder.apiUrl))?.absoluteString ?? Self.defaultCloudHubURL
        let existingKey = pairedFeeders.first(where: {
            $0.deviceId.caseInsensitiveCompare(feeder.deviceId) == .orderedSame
        }).flatMap { KeychainHelper.read(for: $0.id) } ?? ""
        let finalKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? existingKey : apiKey
        try pairFeeder(
            deviceId: feeder.deviceId,
            displayName: "AvianLens \(feeder.deviceId)",
            hubURL: targetHub,
            apiKey: finalKey,
            networkLabel: "Home Wi-Fi (\(feeder.host))"
        )
        if let idx = pairedFeeders.firstIndex(where: { $0.deviceId.caseInsensitiveCompare(feeder.deviceId) == .orderedSame }) {
            pairedFeeders[idx].lastVerifiedLocalIP = feeder.host
        }
    }

    func startLocalDiscovery() {
        stopLocalDiscovery()
        isScanningLAN = true
        discoveredHubs = [
            DiscoveredLocalHub(id: "mdns-default", name: "AvianLens Home Hub (mDNS)", host: "avianlens.local", port: 8000)
        ]

        // Browse both dedicated `_avianlens._tcp` (ESP32 feeders + hubs) and generic `_http._tcp`.
        let serviceTypes: [(type: String, filterByName: Bool)] = [
            ("_avianlens._tcp", false),
            ("_http._tcp", true)
        ]

        for entry in serviceTypes {
            let params = NWParameters()
            params.includePeerToPeer = false
            let browser = NWBrowser(for: .bonjour(type: entry.type, domain: "local."), using: params)
            browser.browseResultsChangedHandler = { [weak self] results, _ in
                guard let self else { return }
                for result in results {
                    guard case let .service(name, type, _, _) = result.endpoint else { continue }
                    if entry.filterByName {
                        let lower = name.lowercased()
                        guard lower.contains("avian") || lower.contains("bird") || lower.contains("feeder") else {
                            continue
                        }
                    }

                    let txtDict = Self.extractTXTDictionary(from: result.metadata)
                    if let txtHub = Self.hubFromTXTRecord(name: name, type: type, metadata: result.metadata) {
                        Task { @MainActor in
                            self.upsertDiscoveredHub(txtHub)
                        }
                    } else {
                        let resolverKey = "\(type)|\(name)"
                        Task { @MainActor in
                            self.resolveBonjourService(
                                key: resolverKey,
                                name: name,
                                type: type,
                                endpoint: result.endpoint,
                                txtDict: txtDict
                            )
                        }
                    }
                }
            }
            browser.stateUpdateHandler = { [weak self] state in
                if case .failed = state {
                    Task { @MainActor in
                        self?.isScanningLAN = false
                    }
                }
            }
            browser.start(queue: monitorQueue)
            bonjourBrowsers.append(browser)
        }

        discoveryStopTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard !Task.isCancelled else { return }
            self?.stopLocalDiscovery()
        }
    }

    private func upsertDiscoveredHub(_ hub: DiscoveredLocalHub) {
        guard Self.isLocalNetworkHost(hub.host) else { return }
        if let idx = discoveredHubs.firstIndex(where: { $0.host.caseInsensitiveCompare(hub.host) == .orderedSame && $0.port == hub.port }) {
            discoveredHubs[idx] = hub
        } else {
            discoveredHubs.append(hub)
        }
    }

    private func upsertDiscoveredFeeder(_ feeder: DiscoveredFeederOnLAN) {
        guard Self.isLocalNetworkHost(feeder.host) else { return }
        if lastBenchCameraIP.isEmpty {
            lastBenchCameraIP = feeder.host
        }
        if let idx = discoveredFeeders.firstIndex(where: { $0.deviceId.caseInsensitiveCompare(feeder.deviceId) == .orderedSame || $0.host == feeder.host }) {
            discoveredFeeders[idx] = feeder
        } else {
            discoveredFeeders.append(feeder)
        }
    }

    private func resolveBonjourService(
        key: String,
        name: String,
        type: String,
        endpoint: NWEndpoint,
        txtDict: [String: String]
    ) {
        guard activeResolvers[key] == nil else { return }

        let tcpParams = NWParameters.tcp
        tcpParams.includePeerToPeer = false
        if let ipOptions = tcpParams.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options {
            ipOptions.version = .v4
        }

        let connection = NWConnection(to: endpoint, using: tcpParams)
        activeResolvers[key] = connection

        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                if let remote = connection.currentPath?.remoteEndpoint,
                   let resolved = Self.extractHostPort(from: remote) {
                    let isAvianService = type.hasPrefix("_avianlens.")
                    let parsedFeeder = Self.parseFeederTXTDictionary(
                        txtDict,
                        name: name,
                        host: resolved.host,
                        port: resolved.port
                    )
                    let hub = DiscoveredLocalHub(
                        id: "bonjour-\(type)-\(name)",
                        name: name,
                        host: resolved.host,
                        port: resolved.port
                    )
                    Task { @MainActor in
                        if let feeder = parsedFeeder {
                            self?.upsertDiscoveredFeeder(feeder)
                        } else if isAvianService {
                            // Fallback: probe /info on discovered _avianlens._tcp feeder
                            self?.probeFeederInfo(name: name, host: resolved.host, port: resolved.port)
                        } else {
                            self?.upsertDiscoveredHub(hub)
                        }
                        self?.finishResolver(key: key)
                    }
                } else {
                    Task { @MainActor in
                        self?.finishResolver(key: key)
                    }
                }
            case .failed, .cancelled:
                Task { @MainActor in
                    self?.finishResolver(key: key)
                }
            default:
                break
            }
        }
        connection.start(queue: monitorQueue)

        // Bound probe duration so unresponsive LAN services never linger
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            self?.finishResolver(key: key)
        }
    }

    private func probeFeederInfo(name: String, host: String, port: Int) {
        let baseStr = port == 80 ? "http://\(host)" : "http://\(host):\(port)"
        guard let url = try? Self.validateLiveCameraPreviewURL(baseStr) else { return }
        Task {
            let api = AvianLensAPI()
            if let info = try? await api.fetchLocalFeederInfo(cameraURL: url) {
                let feeder = DiscoveredFeederOnLAN(
                    id: "lan-\(info.deviceId)-\(host)",
                    name: name,
                    host: host,
                    port: port,
                    deviceId: info.deviceId,
                    apiUrl: info.apiUrl,
                    fwVersion: info.fwVersion,
                    supportsLiveFeed: info.liveFeed
                )
                self.upsertDiscoveredFeeder(feeder)
            } else {
                let fallback = DiscoveredFeederOnLAN(
                    id: "lan-\(name)-\(host)",
                    name: name,
                    host: host,
                    port: port,
                    deviceId: name,
                    apiUrl: Self.defaultCloudHubURL,
                    fwVersion: "1.0.0",
                    supportsLiveFeed: port == 80
                )
                self.upsertDiscoveredFeeder(fallback)
            }
        }
    }

    private func finishResolver(key: String) {
        if let conn = activeResolvers.removeValue(forKey: key) {
            conn.cancel()
        }
    }

    nonisolated private static func extractTXTDictionary(from metadata: NWBrowser.Result.Metadata) -> [String: String] {
        guard case let .bonjour(txt) = metadata else { return [:] }
        var dict: [String: String] = [:]
        for key in ["device_id", "api_url", "fw", "live", "host", "port"] {
            if case let .string(val)? = txt.getEntry(for: key) {
                dict[key] = val
            }
        }
        return dict
    }

    /// Parses `_avianlens._tcp` Bonjour TXT metadata into a structured LAN feeder record.
    /// Pure helper for deterministic unit testing.
    nonisolated static func parseFeederTXTDictionary(
        _ txt: [String: String],
        name: String,
        host: String,
        port: Int
    ) -> DiscoveredFeederOnLAN? {
        let cleanHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isLocalNetworkHost(cleanHost), (1...65535).contains(port) else { return nil }
        guard let rawDevId = txt["device_id"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawDevId.isEmpty else {
            return nil
        }
        let rawApi = (txt["api_url"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let safeApi: String
        if let valid = try? validateFeederHubURL(rawApi) {
            safeApi = valid.absoluteString
        } else {
            safeApi = defaultCloudHubURL
        }
        let fw = (txt["fw"] ?? "1.0.0").trimmingCharacters(in: .whitespacesAndNewlines)
        let liveRaw = (txt["live"] ?? "0").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let supportsLive = liveRaw == "1" || liveRaw == "true"
        return DiscoveredFeederOnLAN(
            id: "lan-\(rawDevId)-\(cleanHost)",
            name: name.isEmpty ? rawDevId : name,
            host: cleanHost,
            port: port,
            deviceId: rawDevId,
            apiUrl: safeApi,
            fwVersion: fw.isEmpty ? "1.0.0" : fw,
            supportsLiveFeed: supportsLive
        )
    }

    nonisolated private static func hubFromTXTRecord(
        name: String,
        type: String,
        metadata: NWBrowser.Result.Metadata
    ) -> DiscoveredLocalHub? {
        guard case let .bonjour(txt) = metadata else { return nil }
        guard case let .string(rawHost)? = txt.getEntry(for: "host") else { return nil }
        let cleanHost = rawHost.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard isLocalNetworkHost(cleanHost) else { return nil }

        var port = 8000
        if case let .string(rawPort)? = txt.getEntry(for: "port"),
           let parsed = Int(rawPort.trimmingCharacters(in: .whitespacesAndNewlines)),
           (1...65535).contains(parsed) {
            port = parsed
        }
        return DiscoveredLocalHub(id: "bonjour-\(type)-\(name)", name: name, host: cleanHost, port: port)
    }

    nonisolated private static func extractHostPort(from endpoint: NWEndpoint) -> (host: String, port: Int)? {
        guard case let .hostPort(host, port) = endpoint else { return nil }
        let portNum = Int(port.rawValue)
        guard (1...65535).contains(portNum) else { return nil }

        switch host {
        case .ipv4(let addr):
            let bytes = [UInt8](addr.rawValue)
            guard bytes.count == 4 else { return nil }
            let ip = "\(bytes[0]).\(bytes[1]).\(bytes[2]).\(bytes[3])"
            return isLocalNetworkHost(ip) ? (ip, portNum) : nil
        case .name(let hostname, _):
            let clean = hostname.trimmingCharacters(in: CharacterSet(charactersIn: "."))
            return isLocalNetworkHost(clean) ? (clean, portNum) : nil
        case .ipv6:
            return nil
        @unknown default:
            return nil
        }
    }
}
