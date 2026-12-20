import Foundation
import CoreBluetooth

struct BLEConfigPayload {
    let pop: String
    let ssid: String
    let pass: String
    let apiUrl: String
    let apiKey: String
    let deviceId: String
}

struct ScannedWiFiNetwork: Codable, Identifiable, Equatable {
    var id: String { ssid }
    let ssid: String
    let rssi: Int

    enum CodingKeys: String, CodingKey {
        case ssid = "s"
        case rssi = "r"
    }
}

/// Native iOS CoreBluetooth provisioning matching firmware/include/config.h
@MainActor
final class BLEProvisioningManager: NSObject, ObservableObject {
    nonisolated static let serviceUUID = CBUUID(string: "7a9c1000-4b2e-4f8a-9c31-1e2d3f4a5b60")
    nonisolated static let configCharUUID = CBUUID(string: "7a9c1001-4b2e-4f8a-9c31-1e2d3f4a5b60")
    nonisolated static let statusCharUUID = CBUUID(string: "7a9c1002-4b2e-4f8a-9c31-1e2d3f4a5b60")
    nonisolated static let scanCharUUID = CBUUID(string: "7a9c1003-4b2e-4f8a-9c31-1e2d3f4a5b60")
    nonisolated static let devicePrefix = "AvianLens-"

    /// Derives canonical feeder device ID from BLE advertised name (`"AvianLens-4480"` -> `"feeder-4480"`).
    nonisolated static func deriveDeviceId(fromBLEName name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix(devicePrefix) {
            let suffix = String(trimmed.dropFirst(devicePrefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !suffix.isEmpty {
                return "feeder-\(suffix)"
            }
        }
        return trimmed.isEmpty ? "feeder-01" : trimmed.lowercased()
    }

    /// Parses compact firmware BLE scan JSON (`[{"s":"505WiFi","r":-57},...]`),
    /// deduplicating by SSID (keeping strongest RSSI) and sorting strongest-first.
    nonisolated static func parseScannedWiFiNetworks(from data: Data) -> [ScannedWiFiNetwork] {
        guard let raw = try? JSONDecoder().decode([ScannedWiFiNetwork].self, from: data) else {
            return []
        }
        var bestBySSID: [String: ScannedWiFiNetwork] = [:]
        for item in raw {
            let clean = item.ssid.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { continue }
            if let existing = bestBySSID[clean] {
                if item.rssi > existing.rssi {
                    bestBySSID[clean] = ScannedWiFiNetwork(ssid: clean, rssi: item.rssi)
                }
            } else {
                bestBySSID[clean] = ScannedWiFiNetwork(ssid: clean, rssi: item.rssi)
            }
        }
        return bestBySSID.values.sorted { lhs, rhs in
            if lhs.rssi != rhs.rssi { return lhs.rssi > rhs.rssi }
            return lhs.ssid < rhs.ssid
        }
    }

    @Published var isBusy = false
    @Published var isScanningNetworks = false
    @Published var scannedNetworks: [ScannedWiFiNetwork] = []
    @Published var nearbyUnpairedFeederName: String?
    @Published var bluetoothStateLabel = "Initializing Bluetooth..."
    @Published var logLines: [String] = [
        "Hold a magnet against the feeder's rear service door for 3 seconds to wake BLE + SoftAP setup."
    ]
    @Published var discoveredName: String?
    @Published var connectedFeederIP: String?
    @Published var didSucceed = false

    private var central: CBCentralManager!
    private var targetPeripheral: CBPeripheral?
    private var configChar: CBCharacteristic?
    private var statusChar: CBCharacteristic?
    private var scanChar: CBCharacteristic?
    private var pendingPayload: BLEConfigPayload?
    private var isScanOnlySession = false
    private var passiveDiscoveryEnabled = false
    private var hasWrittenPayload = false
    private var onProvisionSuccess: ((BLEConfigPayload, String) -> Void)?

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func appendLog(_ text: String) {
        logLines.append(text)
        if logLines.count > 40 {
            logLines.removeFirst(logLines.count - 40)
        }
    }

    func startPassiveDiscovery() {
        passiveDiscoveryEnabled = true
        guard central.state == .poweredOn, !isBusy, targetPeripheral == nil else { return }
        if !logLines.contains(where: { $0.contains("Listening for nearby") }) {
            appendLog("Listening for nearby \(Self.devicePrefix)* feeders over Bluetooth LE...")
        }
        central.scanForPeripherals(withServices: [Self.serviceUUID], options: [
            CBCentralManagerScanOptionAllowDuplicatesKey: false
        ])
    }

    func scanFeederWiFiNetworks() {
        guard central.state == .poweredOn else {
            appendLog("Bluetooth is not powered on (\(bluetoothStateLabel)). Enable Bluetooth in iOS Settings.")
            return
        }
        stop()
        self.isScanOnlySession = true
        self.isScanningNetworks = true
        self.isBusy = true
        self.scannedNetworks = []
        appendLog("Connecting to nearby \(Self.devicePrefix)* feeder to read visible 2.4 GHz networks...")
        central.scanForPeripherals(withServices: [Self.serviceUUID], options: [
            CBCentralManagerScanOptionAllowDuplicatesKey: false
        ])

        Task {
            try? await Task.sleep(nanoseconds: 15_000_000_000)
            if self.isScanningNetworks {
                self.stop()
                self.appendLog("Scan timed out. Wake the feeder into setup mode or type your 2.4 GHz SSID manually.")
            }
        }
    }

    func startProvisioning(payload: BLEConfigPayload, onSuccess: @escaping (BLEConfigPayload, String) -> Void) {
        // Validate authorized hub URL (private LAN OR official AvianLens HTTPS Cloud) before writing to ESP32-S3!
        do {
            _ = try LocalNetworkGuard.validateFeederHubURL(payload.apiUrl)
        } catch {
            appendLog("BLOCKED: \(error.localizedDescription)")
            return
        }

        guard central.state == .poweredOn else {
            appendLog("Bluetooth is not powered on (\(bluetoothStateLabel)). Enable Bluetooth in iOS Settings.")
            return
        }

        stop()
        self.isScanOnlySession = false
        self.isScanningNetworks = false
        self.pendingPayload = payload
        self.onProvisionSuccess = onSuccess
        self.configChar = nil
        self.statusChar = nil
        self.scanChar = nil
        self.hasWrittenPayload = false
        self.didSucceed = false
        self.connectedFeederIP = nil
        self.isBusy = true
        appendLog("Scanning for \(Self.devicePrefix)* feeders over Bluetooth LE...")
        central.scanForPeripherals(withServices: [Self.serviceUUID], options: [
            CBCentralManagerScanOptionAllowDuplicatesKey: false
        ])

        // 25s scan timeout
        Task {
            try? await Task.sleep(nanoseconds: 25_000_000_000)
            if self.isBusy && !self.isScanOnlySession && self.targetPeripheral == nil {
                self.stop()
                self.appendLog("No feeder found nearby. Hold magnet for 3s or use SoftAP fallback (AvianLens-Setup-XXXX).")
            }
        }
    }

    func stop() {
        central.stopScan()
        if let p = targetPeripheral {
            central.cancelPeripheralConnection(p)
        }
        targetPeripheral = nil
        configChar = nil
        statusChar = nil
        scanChar = nil
        isScanOnlySession = false
        passiveDiscoveryEnabled = false
        isScanningNetworks = false
        hasWrittenPayload = false
        isBusy = false
    }

    private func writePendingPayload() {
        guard let peripheral = targetPeripheral,
              let ch = configChar,
              let payload = pendingPayload else { return }

        let dict: [String: String] = [
            "pop": payload.pop,
            "ssid": payload.ssid,
            "pass": payload.pass,
            "api_url": payload.apiUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/")),
            "api_key": payload.apiKey,
            "device_id": payload.deviceId
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: dict) else {
            appendLog("ERROR: Failed to encode JSON payload.")
            stop()
            return
        }

        let maxWriteLength = peripheral.maximumWriteValueLength(for: .withResponse)
        if data.count > maxWriteLength {
            appendLog("ERROR: Config payload (\(data.count) bytes) exceeds BLE MTU write limit (\(maxWriteLength) bytes). Shorten SSID, password, hub URL, or API key, or use SoftAP fallback.")
            stop()
            return
        }

        hasWrittenPayload = true
        appendLog("Sending home 2.4 GHz Wi-Fi & local hub config (\(data.count)B / max \(maxWriteLength)B) to \(peripheral.name ?? "feeder")...")
        peripheral.writeValue(data, for: ch, type: .withResponse)
    }
}

extension BLEProvisioningManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let label: String
        switch central.state {
        case .poweredOn: label = "Bluetooth Ready"
        case .poweredOff: label = "Bluetooth Off"
        case .unauthorized: label = "Bluetooth Permission Denied"
        case .unsupported: label = "BLE Unsupported (Simulator)"
        default: label = "Checking Bluetooth..."
        }
        Task { @MainActor in
            self.bluetoothStateLabel = label
            if central.state == .poweredOn && self.passiveDiscoveryEnabled && !self.isBusy && self.targetPeripheral == nil {
                self.startPassiveDiscovery()
            }
        }
    }

    nonisolated func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        guard name.hasPrefix(Self.devicePrefix) || advertisementData[CBAdvertisementDataServiceUUIDsKey] != nil else {
            return
        }
        Task { @MainActor in
            self.central.stopScan()
            self.targetPeripheral = peripheral
            self.discoveredName = name.isEmpty ? "AvianLens Feeder" : name
            self.nearbyUnpairedFeederName = self.discoveredName
            peripheral.delegate = self
            if !self.isBusy {
                // Auto-detected in passive mode: read visible 2.4 GHz Wi-Fi list once for autofill
                self.isScanOnlySession = true
                self.isScanningNetworks = true
                self.isBusy = true
                self.appendLog("Auto-detected \(self.discoveredName!) (RSSI \(RSSI) dBm)! Loading 2.4 GHz Wi-Fi autofill...")
            } else {
                self.appendLog("Found \(self.discoveredName!) (RSSI \(RSSI) dBm). Connecting...")
            }
            self.central.connect(peripheral, options: nil)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor in
            self.appendLog("Connected! Discovering AvianLens provisioning service...")
            peripheral.discoverServices([Self.serviceUUID])
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        Task { @MainActor in
            self.appendLog("Connection failed: \(error?.localizedDescription ?? "Unknown error")")
            self.isBusy = false
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        Task { @MainActor in
            if !self.didSucceed && self.isBusy {
                self.appendLog("Feeder disconnected before confirmation.")
                self.isBusy = false
            }
        }
    }
}

extension BLEProvisioningManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        Task { @MainActor in
            if let error {
                self.appendLog("Service discovery error: \(error.localizedDescription)")
                self.stop()
                return
            }
            guard let service = peripheral.services?.first(where: { $0.uuid == Self.serviceUUID }) else {
                self.appendLog("AvianLens GATT service not found on device.")
                self.stop()
                return
            }
            peripheral.discoverCharacteristics([Self.configCharUUID, Self.statusCharUUID, Self.scanCharUUID], for: service)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        Task { @MainActor in
            if let error {
                self.appendLog("Characteristic discovery error: \(error.localizedDescription)")
                self.stop()
                return
            }
            var discoveredStatus: CBCharacteristic?
            var discoveredConfig: CBCharacteristic?
            var discoveredScan: CBCharacteristic?
            for ch in service.characteristics ?? [] {
                if ch.uuid == Self.statusCharUUID {
                    discoveredStatus = ch
                } else if ch.uuid == Self.configCharUUID {
                    discoveredConfig = ch
                } else if ch.uuid == Self.scanCharUUID {
                    discoveredScan = ch
                }
            }
            self.scanChar = discoveredScan

            if self.isScanOnlySession {
                if let scanCh = discoveredScan {
                    self.appendLog("Reading visible 2.4 GHz Wi-Fi networks from feeder...")
                    peripheral.readValue(for: scanCh)
                } else {
                    self.appendLog("Feeder firmware does not expose BLE Wi-Fi scan list yet; enter SSID manually or use SoftAP.")
                    self.stop()
                }
                return
            }

            guard let statusCh = discoveredStatus, let configCh = discoveredConfig else {
                self.appendLog("ERROR: Required AvianLens GATT characteristics (config/status) were not found.")
                self.stop()
                return
            }
            self.statusChar = statusCh
            self.configChar = configCh
            if let scanCh = discoveredScan {
                peripheral.readValue(for: scanCh)
            }
            self.appendLog("Subscribing to feeder status notifications before sending config...")
            // Per PROTOCOL_CONTRACT §1: wait for didUpdateNotificationStateFor before writing config JSON.
            peripheral.setNotifyValue(true, for: statusCh)
        }
    }

    nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard characteristic.uuid == Self.statusCharUUID else { return }
        let isNotifying = characteristic.isNotifying
        Task { @MainActor in
            if let error {
                self.appendLog("ERROR: Status notification subscribe failed: \(error.localizedDescription)")
                self.stop()
                return
            }
            guard isNotifying else {
                self.appendLog("ERROR: Feeder status notifications were not enabled.")
                self.stop()
                return
            }
            guard !self.hasWrittenPayload else { return }
            self.writePendingPayload()
        }
    }

    nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard characteristic.uuid == Self.configCharUUID else { return }
        Task { @MainActor in
            if let error {
                self.appendLog("ERROR: BLE config write failed: \(error.localizedDescription)")
                self.stop()
                return
            }
            self.appendLog("Config payload acknowledged by feeder. Waiting for Wi-Fi status...")
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        if characteristic.uuid == Self.scanCharUUID {
            let value = characteristic.value
            Task { @MainActor in
                if let error {
                    self.appendLog("Wi-Fi scan read error: \(error.localizedDescription)")
                } else if let data = value {
                    let parsed = Self.parseScannedWiFiNetworks(from: data)
                    self.scannedNetworks = parsed
                    self.appendLog("Loaded \(parsed.count) visible 2.4 GHz network(s) from feeder.")
                }
                if self.isScanOnlySession {
                    self.stop()
                }
            }
            return
        }

        guard characteristic.uuid == Self.statusCharUUID else { return }
        if let error {
            Task { @MainActor in
                self.appendLog("Status notification read error: \(error.localizedDescription)")
            }
            return
        }
        guard let data = characteristic.value,
              let msg = String(data: data, encoding: .utf8) else { return }
        Task { @MainActor in
            self.appendLog("Feeder → \(msg)")
            if msg.hasPrefix("CONNECTED:") {
                let ip = String(msg.dropFirst("CONNECTED:".count))
                self.connectedFeederIP = ip
                self.didSucceed = true
                self.isBusy = false
                if let payload = self.pendingPayload {
                    self.onProvisionSuccess?(payload, ip)
                }
            } else if msg.contains("FAIL") || msg.contains("ERR") {
                self.isBusy = false
            }
        }
    }
}
