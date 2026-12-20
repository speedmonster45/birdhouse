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

/// Native iOS CoreBluetooth provisioning matching firmware/include/config.h
@MainActor
final class BLEProvisioningManager: NSObject, ObservableObject {
    nonisolated static let serviceUUID = CBUUID(string: "7a9c1000-4b2e-4f8a-9c31-1e2d3f4a5b60")
    nonisolated static let configCharUUID = CBUUID(string: "7a9c1001-4b2e-4f8a-9c31-1e2d3f4a5b60")
    nonisolated static let statusCharUUID = CBUUID(string: "7a9c1002-4b2e-4f8a-9c31-1e2d3f4a5b60")
    nonisolated static let devicePrefix = "AvianLens-"

    @Published var isBusy = false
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
    private var pendingPayload: BLEConfigPayload?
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

    func startProvisioning(payload: BLEConfigPayload, onSuccess: @escaping (BLEConfigPayload, String) -> Void) {
        // Strictly validate local hub URL before writing to the ESP32-S3!
        do {
            _ = try LocalNetworkGuard.validateLocalHubURL(payload.apiUrl)
        } catch {
            appendLog("BLOCKED: \(error.localizedDescription)")
            return
        }

        guard central.state == .poweredOn else {
            appendLog("Bluetooth is not powered on (\(bluetoothStateLabel)). Enable Bluetooth in iOS Settings.")
            return
        }

        self.pendingPayload = payload
        self.onProvisionSuccess = onSuccess
        self.configChar = nil
        self.statusChar = nil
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
            if self.isBusy && self.targetPeripheral == nil {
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
            peripheral.delegate = self
            self.appendLog("Found \(self.discoveredName!) (RSSI \(RSSI) dBm). Connecting...")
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
            peripheral.discoverCharacteristics([Self.configCharUUID, Self.statusCharUUID], for: service)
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
            for ch in service.characteristics ?? [] {
                if ch.uuid == Self.statusCharUUID {
                    discoveredStatus = ch
                } else if ch.uuid == Self.configCharUUID {
                    discoveredConfig = ch
                }
            }
            guard let statusCh = discoveredStatus, let configCh = discoveredConfig else {
                self.appendLog("ERROR: Required AvianLens GATT characteristics (config/status) were not found.")
                self.stop()
                return
            }
            self.statusChar = statusCh
            self.configChar = configCh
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
