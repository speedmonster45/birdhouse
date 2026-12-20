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
        activeFeeder?.hubURL ?? ""
    }

    var activeDeviceId: String {
        activeFeeder?.deviceId ?? ""
    }

    var activeApiKey: String {
        guard let f = activeFeeder else { return "" }
        return KeychainHelper.read(for: f.id) ?? ""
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

        let key = KeychainHelper.read(for: match.id) ?? ""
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

    func startLocalDiscovery() {
        stopLocalDiscovery()
        isScanningLAN = true
        discoveredHubs = [
            DiscoveredLocalHub(id: "mdns-default", name: "AvianLens Home Hub (mDNS)", host: "avianlens.local", port: 8000)
        ]

        // Browse both dedicated `_avianlens._tcp` and generic `_http._tcp` Bonjour services.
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

                    // Prefer explicit TXT host/port metadata when advertised; otherwise resolve
                    // the real IPv4 host and port over Network.framework rather than guessing.
                    if let txtHub = Self.hubFromTXTRecord(name: name, type: type, metadata: result.metadata) {
                        Task { @MainActor in
                            self.upsertDiscoveredHub(txtHub)
                        }
                    } else {
                        let resolverKey = "\(type)|\(name)"
                        Task { @MainActor in
                            self.resolveBonjourService(key: resolverKey, name: name, type: type, endpoint: result.endpoint)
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
            try? await Task.sleep(nanoseconds: 5_000_000_000)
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

    private func resolveBonjourService(key: String, name: String, type: String, endpoint: NWEndpoint) {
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
                    let hub = DiscoveredLocalHub(
                        id: "bonjour-\(type)-\(name)",
                        name: name,
                        host: resolved.host,
                        port: resolved.port
                    )
                    Task { @MainActor in
                        self?.upsertDiscoveredHub(hub)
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

    private func finishResolver(key: String) {
        if let conn = activeResolvers.removeValue(forKey: key) {
            conn.cancel()
        }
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
