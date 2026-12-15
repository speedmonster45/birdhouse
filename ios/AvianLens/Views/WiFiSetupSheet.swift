import SwiftUI

struct WiFiSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var networkGuard: LocalNetworkGuard
    @EnvironmentObject var store: AvianLensStore

    @StateObject private var ble = BLEProvisioningManager()

    @State private var ssid: String = ""
    @State private var wifiPass: String = ""
    @State private var hubURL: String = "http://avianlens.local:8000"
    @State private var apiKey: String = "dev-feeder-key"
    @State private var popPin: String = "BIRD-2026"
    @State private var deviceId: String = "feeder-01"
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
                        Text("1. Snap on the 2.4 GHz u.FL antenna.\n2. Hold a magnet against the feeder's rear door for 3 seconds.\n3. Enter your home 2.4 GHz Wi-Fi and local hub URL below.")
                            .font(.system(size: 12.5))
                            .foregroundColor(Color(hex: 0xB8CEC8))
                            .lineSpacing(3)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LinearGradient(colors: [p.brandDeep, p.brand], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(RoundedRectangle(cornerRadius: 16))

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

                        inputField("Home 2.4 GHz Wi-Fi SSID (case-sensitive)", text: $ssid, palette: p)
                        secureField("Wi-Fi Password", text: $wifiPass, palette: p)
                        inputField("Local Hub URL (http://avianlens.local:8000)", text: $hubURL, palette: p)
                        inputField("Feeder Friendly Name", text: $displayName, palette: p)

                        HStack(spacing: 10) {
                            inputField("Device ID", text: $deviceId, palette: p)
                            inputField("PoP PIN", text: $popPin, palette: p)
                        }
                        inputField("Hub API Key", text: $apiKey, palette: p)

                        Text("🔒 Only private local-network Hub URLs (.local, 192.168.x.x, 10.x.x.x) are permitted so your camera never connects to external networks.")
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
                                try? networkGuard.pairFeeder(
                                    deviceId: sent.deviceId,
                                    displayName: displayName,
                                    hubURL: sent.apiUrl,
                                    apiKey: sent.apiKey,
                                    networkLabel: "Home Wi-Fi (\(sent.ssid))"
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
                hubURL = networkGuard.activeHubURL
                deviceId = networkGuard.activeDeviceId
                apiKey = networkGuard.activeApiKey
                if let active = networkGuard.activeFeeder {
                    displayName = active.displayName
                }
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
