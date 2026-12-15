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

    @Published private(set) var isOnWiFi: Bool = false
    @Published private(set) var isConnected: Bool = false
    @Published private(set) var connectionSummary: String = "Checking network..."
    @Published private(set) var discoveredHubs: [DiscoveredLocalHub] = []
    @Published private(set) var isScanningLAN: Bool = false

    @Published var pairedFeeders: [PairedFeeder] = [] {
        didSet { persistPairedFeeders() }
    }
    @Published var activeFeederId: String = "" {
        didSet { UserDefaults.standard.set(activeFeederId, forKey: Self.activeIdKey) }
    }

    var activeFeeder: PairedFeeder? {
        pairedFeeders.first(where: { $0.id == activeFeederId }) ?? pairedFeeders.first
    }

    var activeHubURL: String {
        activeFeeder?.hubURL ?? "http://avianlens.local:8000"
    }

    var activeDeviceId: String {
        activeFeeder?.deviceId ?? "feeder-01"
    }

    var activeApiKey: String {
        guard let f = activeFeeder else { return "dev-feeder-key" }
        return KeychainHelper.read(for: f.id) ?? "dev-feeder-key"
    }

    private let pathMonitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "com.avianlens.netmonitor")
    private var bonjourBrowser: NWBrowser?

    init() {
        loadPairedFeeders()
        startNetworkMonitor()
        startLocalDiscovery()
    }

    deinit {
        pathMonitor.cancel()
        bonjourBrowser?.cancel()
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

    /// Gatekeeper invoked before ANY remote feeder command (snapshot, settings update, USB snap).
    func authorizeRemoteControl(for deviceId: String, hubURL: String) throws -> (url: URL, apiKey: String) {
        let validURL = try Self.validateLocalHubURL(hubURL)

        // Allow simulator loopback or Wi-Fi LAN only
        let isLoopback = validURL.host == "localhost" || validURL.host == "127.0.0.1"
        if !isOnWiFi && !isLoopback {
            throw LocalNetworkError.notOnWiFi
        }

        // Must belong to user's explicitly paired feeder whitelist
        guard let match = pairedFeeders.first(where: {
            $0.deviceId.caseInsensitiveCompare(deviceId) == .orderedSame &&
            $0.hubURL.caseInsensitiveCompare(validURL.absoluteString) == .orderedSame
        }) else {
            throw LocalNetworkError.deviceNotPaired(deviceId)
        }

        let key = KeychainHelper.read(for: match.id) ?? "dev-feeder-key"
        return (validURL, key)
    }

    var canRemoteControlActiveFeeder: Bool {
        guard let feeder = activeFeeder else { return false }
        guard let url = try? Self.validateLocalHubURL(feeder.hubURL) else { return false }
        let isLoopback = url.host == "localhost" || url.host == "127.0.0.1"
        return isOnWiFi || isLoopback
    }

    // MARK: - Paired Device Registry

    func pairFeeder(
        deviceId: String,
        displayName: String,
        hubURL: String,
        apiKey: String,
        networkLabel: String = "Home Wi-Fi"
    ) throws {
        let validURL = try Self.validateLocalHubURL(hubURL)
        let cleanDevId = deviceId.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? cleanDevId
            : displayName.trimmingCharacters(in: .whitespacesAndNewlines)

        let entry = PairedFeeder(
            deviceId: cleanDevId,
            displayName: cleanName,
            hubURL: validURL.absoluteString,
            pairedAt: Date(),
            lastVerifiedLocalIP: validURL.host,
            networkLabel: networkLabel
        )
        KeychainHelper.save(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: entry.id)

        if let idx = pairedFeeders.firstIndex(where: { $0.id == entry.id }) {
            pairedFeeders[idx] = entry
        } else {
            pairedFeeders.append(entry)
        }
        activeFeederId = entry.id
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
            // Seed default local-network mDNS hub entry (strictly .local — never public WAN)
            let defaultFeeder = PairedFeeder(
                deviceId: "feeder-01",
                displayName: "Backyard Feeder #1",
                hubURL: "http://avianlens.local:8000",
                pairedAt: Date(),
                lastVerifiedLocalIP: "avianlens.local",
                networkLabel: "Home Local Wi-Fi"
            )
            self.pairedFeeders = [defaultFeeder]
            KeychainHelper.save("dev-feeder-key", for: defaultFeeder.id)
        }
        let savedActive = UserDefaults.standard.string(forKey: Self.activeIdKey) ?? ""
        self.activeFeederId = savedActive.isEmpty ? (pairedFeeders.first?.id ?? "") : savedActive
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

            let summary: String
            if !ok {
                summary = "Offline (On-the-Go Song Catching Active)"
            } else if wifi {
                summary = "Local Wi-Fi Connected (Paired Feeders Authorized)"
            } else if cellular {
                summary = "Cellular / Away — Feeder Remote Locked (LAN-Only)"
            } else {
                summary = "Local Interface Active"
            }

            Task { @MainActor in
                self?.isOnWiFi = wifi
                self?.isConnected = ok
                self?.connectionSummary = summary
            }
        }
        pathMonitor.start(queue: monitorQueue)
    }

    func startLocalDiscovery() {
        bonjourBrowser?.cancel()
        isScanningLAN = true
        discoveredHubs = [
            DiscoveredLocalHub(id: "mdns-default", name: "AvianLens Home Hub (mDNS)", host: "avianlens.local", port: 8000)
        ]

        let params = NWParameters()
        params.includePeerToPeer = false
        let browser = NWBrowser(for: .bonjour(type: "_http._tcp", domain: "local."), using: params)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            var found: [DiscoveredLocalHub] = [
                DiscoveredLocalHub(id: "mdns-default", name: "AvianLens Home Hub (mDNS)", host: "avianlens.local", port: 8000)
            ]
            for result in results {
                if case let .service(name, _, _, _) = result.endpoint {
                    let lower = name.lowercased()
                    if lower.contains("avian") || lower.contains("bird") || lower.contains("feeder") {
                        let safeHost = name.replacingOccurrences(of: " ", with: "-").lowercased() + ".local"
                        let hub = DiscoveredLocalHub(id: "bonjour-\(name)", name: name, host: safeHost, port: 8000)
                        if !found.contains(where: { $0.host == hub.host }) {
                            found.append(hub)
                        }
                    }
                }
            }
            Task { @MainActor in
                self?.discoveredHubs = found
            }
        }
        browser.stateUpdateHandler = { [weak self] state in
            if case .failed = state {
                Task { @MainActor in self?.isScanningLAN = false }
            }
        }
        browser.start(queue: monitorQueue)
        self.bonjourBrowser = browser

        Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            self.isScanningLAN = false
        }
    }
}
