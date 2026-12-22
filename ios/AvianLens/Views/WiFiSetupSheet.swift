import SwiftUI

struct WiFiSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var networkGuard: LocalNetworkGuard
    @EnvironmentObject var store: AvianLensStore

    @StateObject private var ble = BLEProvisioningManager()

    @State private var ssid: String = ""
    @State private var wifiPass: String = ""
    @State private var useCloudHubMode: Bool = true
    @State private var hubURL: String = LocalNetworkGuard.defaultCloudHubURL
    @State private var apiKey: String = ""
    @State private var popPin: String = "BIRD-2026"
    @State private var deviceId: String = "feeder-4480"
    @State private var displayName: String = "Backyard Feeder #1"

    var body: some View {
        let p = theme.palette

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Header Card
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .foregroundColor(p.amber)
                            Text("Bluetooth LE & SoftAP Wi-Fi Pairing")
                                .font(SanctuaryFont.serif(18, weight: .bold))
                                .foregroundColor(.white)
                        }
                        Text("1. Snap on the 2.4 GHz u.FL antenna.\n2. If the feeder already has Wi-Fi saved, hold a magnet on the reed switch for 3 seconds to reset Wi-Fi.\n3. Enter your home 2.4 GHz Wi-Fi and backend settings below.")
                            .font(.system(size: 12.5))
                            .foregroundColor(Color(hex: 0xB8CEC8))
                            .lineSpacing(3)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LinearGradient(colors: [p.brandDeep, p.brand], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    // Auto-Detected Feeder Already on Wi-Fi Banner (Zero BLE needed!)
                    if !networkGuard.discoveredFeeders.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("FEEDER ALREADY ON YOUR WI-FI")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(p.sageInk)
                            ForEach(networkGuard.discoveredFeeders) { feeder in
                                HStack(spacing: 10) {
                                    Circle()
                                        .fill(Color(hex: 0x4ADE80))
                                        .frame(width: 9, height: 9)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(feeder.deviceId) (\(feeder.host))")
                                            .font(.system(size: 13.5, weight: .bold))
                                            .foregroundColor(p.ink)
                                        Text("Already connected to Wi-Fi — tap Connect to link & watch live!")
                                            .font(.system(size: 11.5))
                                            .foregroundColor(p.inkSoft)
                                    }
                                    Spacer()
                                    Button {
                                        try? networkGuard.connectDiscoveredFeeder(feeder, apiKey: apiKey)
                                        store.showToast("Connected \(feeder.deviceId)!")
                                        Task { await store.refreshAll() }
                                        dismiss()
                                        store.openLiveFeed(host: feeder.host)
                                    } label: {
                                        Text("Connect")
                                            .font(.system(size: 12.5, weight: .bold))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(p.accent)
                                            .foregroundColor(.white)
                                            .clipShape(Capsule())
                                    }
                                }
                            }
                        }
                        .padding(14)
                        .background(p.sageBg)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(hex: 0x4ADE80).opacity(0.5), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    // Nearby Unpaired BLE Feeder Banner
                    if let bleName = ble.nearbyUnpairedFeederName {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(Color(hex: 0x4ADE80))
                            Text("Detected \(bleName) via Bluetooth — Device ID autofilled!")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(p.ink)
                            Spacer()
                        }
                        .padding(12)
                        .background(p.surface)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: 0x4ADE80).opacity(0.6), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    // Form Card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Bluetooth Status:")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(p.inkSoft)
                            Spacer()
                            Text(ble.bluetoothStateLabel)
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(p.sageInk)
                        }

                        // Scan Feeder for 2.4 GHz Wi-Fi Networks (Tap-to-Autofill)
                        VStack(alignment: .leading, spacing: 8) {
                            Button {
                                ble.scanFeederWiFiNetworks()
                            } label: {
                                HStack(spacing: 8) {
                                    if ble.isScanningNetworks {
                                        ProgressView()
                                    } else {
                                        Image(systemName: "wifi.circle.fill")
                                    }
                                    Text(ble.isScanningNetworks ? "Reading 2.4 GHz Networks from Feeder..." : "Scan Feeder for 2.4 GHz Wi-Fi (Autofill)")
                                        .font(.system(size: 12.5, weight: .bold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(p.sageBg)
                                .foregroundColor(p.sageInk)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .disabled(ble.isBusy)

                            if !ble.scannedNetworks.isEmpty {
                                Text("TAP A 2.4 GHz NETWORK TO AUTOFILL")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(p.inkSoft)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(ble.scannedNetworks) { net in
                                            let selected = ssid == net.ssid
                                            Button {
                                                ssid = net.ssid
                                            } label: {
                                                HStack(spacing: 4) {
                                                    Text(net.ssid)
                                                        .font(.system(size: 12, weight: .bold))
                                                    Text("\(net.rssi) dBm")
                                                        .font(.system(size: 10.5, design: .monospaced))
                                                        .opacity(0.8)
                                                }
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .background(selected ? p.accent : p.surfaceAlt)
                                                .foregroundColor(selected ? .white : p.ink)
                                                .overlay(RoundedRectangle(cornerRadius: 9).stroke(selected ? p.accent : p.border, lineWidth: 1))
                                                .clipShape(RoundedRectangle(cornerRadius: 9))
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        inputField("Home 2.4 GHz Wi-Fi SSID (case-sensitive)", text: $ssid, palette: p)
                        secureField("Wi-Fi Password", text: $wifiPass, palette: p)

                        if AppEnvironment.isDevApp {
                            Picker("Backend Destination", selection: $useCloudHubMode) {
                                Text("AvianLens Cloud (Render)").tag(true)
                                Text("Local Home Hub").tag(false)
                            }
                            .pickerStyle(.segmented)
                            .onChange(of: useCloudHubMode) { _, isCloud in
                                hubURL = isCloud ? LocalNetworkGuard.defaultCloudHubURL : "http://avianlens.local:8000"
                            }

                            inputField("Backend URL", text: $hubURL, palette: p)
                        }
                        inputField("Feeder Friendly Name", text: $displayName, palette: p)

                        HStack(spacing: 10) {
                            inputField("Device ID", text: $deviceId, palette: p)
                            inputField("PoP PIN", text: $popPin, palette: p)
                        }
                        secureField("Feeder API Key", text: $apiKey, palette: p)

                        Text("🔒 Allows official AvianLens HTTPS Cloud (avianlens-prod.onrender.com) or private local-network URLs (.local, 192.168.x.x, 10.x.x.x) only.")
                            .font(.system(size: 11.5))
                            .foregroundColor(p.inkSoft)

                        Button {
                            let payload = BLEConfigPayload(
                                pop: popPin.trimmingCharacters(in: .whitespacesAndNewlines),
                                ssid: ssid.trimmingCharacters(in: .whitespacesAndNewlines),
                                pass: wifiPass,
                                apiUrl: hubURL.trimmingCharacters(in: .whitespacesAndNewlines),
                                apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
                                deviceId: deviceId.trimmingCharacters(in: .whitespacesAndNewlines)
                            )
                            ble.startProvisioning(payload: payload) { sent, ip in
                                if LocalNetworkGuard.isLocalNetworkHost(ip) {
                                    networkGuard.lastBenchCameraIP = ip
                                }
                                try? networkGuard.pairFeeder(
                                    deviceId: sent.deviceId,
                                    displayName: displayName,
                                    hubURL: sent.apiUrl,
                                    apiKey: sent.apiKey,
                                    networkLabel: "Home Wi-Fi (\(sent.ssid))",
                                    verifiedLocalIP: ip
                                )
                                store.showToast("Paired \(sent.deviceId) on \(sent.ssid) (\(ip))!")
                                Task { await store.refreshAll() }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                if ble.isBusy { ProgressView().tint(.white) }
                                Text(ble.isBusy ? "Pairing via Bluetooth LE..." : "Pair & Send Wi-Fi Over Bluetooth LE")
                                    .font(.system(size: 14.5, weight: .bold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(ssid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || ble.isBusy ? p.inkSoft.opacity(0.4) : p.accent)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .disabled(ssid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || ble.isBusy)

                        // SoftAP Fallback Button
                        Button {
                            if let url = URL(string: "http://192.168.4.1") {
                                UIApplication.shared.open(url)
                            }
                        } label: {
                            Text("Or Open SoftAP Portal (Join AvianLens-Setup-XXXX → 192.168.4.1)")
                                .font(.system(size: 12.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(p.surfaceAlt)
                                .foregroundColor(p.ink)
                                .overlay(RoundedRectangle(cornerRadius: 11).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                        }
                    }
                    .padding(16)
                    .background(p.surface)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    // Live Provisioning Terminal Log
                    VStack(alignment: .leading, spacing: 6) {
                        Text("PROVISIONING LOG")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(Color(hex: 0x9BB2AC))
                        ForEach(Array(ble.logLines.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(Color(hex: 0x9BE3BE))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color(hex: 0x112320))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .padding(16)
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Feeder Wi-Fi Setup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        ble.stop()
                        dismiss()
                    }
                    .foregroundColor(p.accent)
                }
            }
            .onAppear {
                networkGuard.startLocalDiscovery()
                ble.startPassiveDiscovery()
                if !networkGuard.activeHubURL.isEmpty {
                    hubURL = networkGuard.activeHubURL
                    useCloudHubMode = LocalNetworkGuard.isOfficialAvianLensCloudURL(networkGuard.activeHubURL)
                } else {
                    hubURL = LocalNetworkGuard.defaultCloudHubURL
                    useCloudHubMode = true
                }
                if !networkGuard.activeDeviceId.isEmpty {
                    deviceId = networkGuard.activeDeviceId
                }
                if !networkGuard.activeApiKey.isEmpty {
                    apiKey = networkGuard.activeApiKey
                } else if AppEnvironment.isDevApp && apiKey.isEmpty {
                    apiKey = "dev-feeder-key"
                }
                if let active = networkGuard.activeFeeder {
                    displayName = active.displayName
                }
            }
            .onChange(of: ble.discoveredName) { _, newName in
                if let name = newName, !name.isEmpty {
                    deviceId = BLEProvisioningManager.deriveDeviceId(fromBLEName: name)
                }
            }
            .onDisappear {
                ble.stop()
            }
        }
    }

    private func inputField(_ title: String, text: Binding<String>, palette p: SanctuaryPalette) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundColor(p.inkSoft)
            TextField(title, text: text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(10)
                .background(p.bg)
                .foregroundColor(p.ink)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    private func secureField(_ title: String, text: Binding<String>, palette p: SanctuaryPalette) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundColor(p.inkSoft)
            SecureField(title, text: text)
                .padding(10)
                .background(p.bg)
                .foregroundColor(p.ink)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }
}
