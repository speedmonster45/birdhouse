import SwiftUI

struct FeederSettingsView: View {
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var networkGuard: LocalNetworkGuard
    @EnvironmentObject var flags: FeatureFlagStore
    @EnvironmentObject var auth: AuthManager
    @EnvironmentObject var pushManager: PushNotificationManager
    @EnvironmentObject var watchBridge: PhoneWatchBridge
    @EnvironmentObject var store: AvianLensStore

    @State private var cooldownText: String = "30"
    @State private var showManualPairAlert = false
    @State private var newDeviceId = "feeder-02"
    @State private var newDisplayName = "Patio Feeder"
    @State private var newHubURL = "http://avianlens.local:8000"
    @State private var newApiKey = "dev-feeder-key"
    @State private var manualPairError: String?
    @State private var showABMetricsSheet = false
    @State private var abSummary: ExperimentsSummaryPayload?
    @State private var loadingABSummary = false

    var body: some View {
        let p = theme.palette
        let st = store.feederStatus
        let confPct = Int(store.minConfidencePct.rounded())

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ParallaxScrollTracker()
                // 0. Cross-Platform Account & Google SSO Card (Prod + App)
                if flags.googleSSOAuth {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Account & Google SSO")
                                    .font(SanctuaryFont.serif(19, weight: .bold))
                                    .foregroundColor(p.ink)
                                Text(auth.currentUser != nil
                                     ? "Signed in as \(auth.currentUser!.displayName) (\(auth.currentUser!.email))"
                                     : "Sign in or sign up with Email or Google SSO — shared with AvianLens Web Prod.")
                                    .font(.system(size: 12.5))
                                    .foregroundColor(p.inkSoft)
                            }
                            Spacer()
                            Image(systemName: auth.isSignedIn ? "person.crop.circle.badge.checkmark" : "person.crop.circle")
                                .font(.system(size: 24))
                                .foregroundColor(auth.isSignedIn ? p.sageInk : p.accent)
                        }

                        Button {
                            store.isAccountSheetOpen = true
                        } label: {
                            Text(auth.isSignedIn ? "Manage Account & Sign Out" : "Sign In / Continue with Google")
                                .font(.system(size: 13.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(auth.isSignedIn ? p.surfaceAlt : p.accent)
                                .foregroundColor(auth.isSignedIn ? p.ink : .white)
                                .overlay(RoundedRectangle(cornerRadius: 11).stroke(auth.isSignedIn ? p.border : Color.clear, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                        }
                    }
                    .padding(16)
                    .background(p.surface)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .shadow(color: p.shadowColor, radius: 10, x: 0, y: 4)
                }

                // 1. Local Wi-Fi Isolation & Paired Devices Panel
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Local Wi-Fi & Paired Devices")
                                .font(SanctuaryFont.serif(19, weight: .bold))
                                .foregroundColor(p.ink)
                            Text("Strict LAN-only control — only YOUR paired feeders on this home Wi-Fi can be controlled.")
                                .font(.system(size: 12.5))
                                .foregroundColor(p.inkSoft)
                        }
                        Spacer()
                        Image(systemName: networkGuard.isOnWiFi ? "lock.shield.fill" : "wifi.slash")
                            .font(.system(size: 22))
                            .foregroundColor(networkGuard.isOnWiFi ? p.sageInk : p.amber)
                    }

                    // Live Network Status Pill
                    HStack(spacing: 8) {
                        Circle()
                            .fill(networkGuard.isOnWiFi ? Color(hex: 0x4ADE80) : p.amber)
                            .frame(width: 9, height: 9)
                        Text(networkGuard.connectionSummary)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(networkGuard.isOnWiFi ? p.sageInk : p.warnInk)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(networkGuard.isOnWiFi ? p.sageBg : p.warnBg)
                    .clipShape(RoundedRectangle(cornerRadius: 11))

                    // Paired Feeders Whitelist
                    VStack(alignment: .leading, spacing: 8) {
                        Text("AUTHORIZED PAIRED FEEDERS (\(networkGuard.pairedFeeders.count))")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(p.inkSoft)

                        ForEach(networkGuard.pairedFeeders) { feeder in
                            let isSelected = feeder.id == networkGuard.activeFeeder?.id
                            HStack(spacing: 10) {
                                Button {
                                    networkGuard.selectActiveFeeder(feeder)
                                    Task { await store.refreshAll() }
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .foregroundColor(isSelected ? p.accent : p.inkSoft)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(feeder.displayName)
                                                .font(.system(size: 14, weight: .bold))
                                                .foregroundColor(p.ink)
                                            Text("\(feeder.deviceId) • \(feeder.hubURL)")
                                                .font(.system(size: 11.5))
                                                .foregroundColor(p.inkSoft)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                    }
                                }

                                if networkGuard.pairedFeeders.count > 1 {
                                    Button {
                                        networkGuard.removePairedFeeder(feeder)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 13))
                                            .foregroundColor(p.accent)
                                    }
                                }
                            }
                            .padding(11)
                            .background(isSelected ? p.accent.opacity(0.10) : p.surfaceAlt)
                            .overlay(RoundedRectangle(cornerRadius: 11).stroke(isSelected ? p.accent : p.border, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 11))
                        }
                    }

                    // Local Bonjour Hub Scan Row
                    HStack(spacing: 8) {
                        Button {
                            store.isWiFiSetupOpen = true
                        } label: {
                            Label("Pair Feeder (BLE / Wi-Fi)", systemImage: "antenna.radiowaves.left.and.right")
                                .font(.system(size: 13, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(p.accent)
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                        }

                        Button {
                            networkGuard.startLocalDiscovery()
                            showManualPairAlert = true
                        } label: {
                            Label("Add Local", systemImage: "plus")
                                .font(.system(size: 13, weight: .bold))
                                .padding(.horizontal, 13)
                                .padding(.vertical, 10)
                                .background(p.surfaceAlt)
                                .foregroundColor(p.ink)
                                .overlay(RoundedRectangle(cornerRadius: 11).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                        }
                    }
                }
                .padding(16)
                .background(p.surface)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: p.shadowColor, radius: 10, x: 0, y: 4)

                // 2. Feeder Telemetry & Remote Controls Panel
                VStack(alignment: .leading, spacing: 10) {
                    Text("Feeder Telemetry & Controls")
                        .font(SanctuaryFont.serif(19, weight: .bold))
                        .foregroundColor(p.ink)
                    Text("Live status from your paired XIAO ESP32-S3 Sense on this network.")
                        .font(.system(size: 13))
                        .foregroundColor(p.inkSoft)

                    telemetryRow("Active Device", networkGuard.activeDeviceId, palette: p)
                    telemetryRow("Connection", st.online ? "Online (Local Wi-Fi)" : (store.hubConnected ? "Deep Sleep / Bench" : "Hub Unreachable"), palette: p)
                    telemetryRow("Battery", st.batteryMv > 0 ? "\(st.batteryPct)% (\(st.batteryMv) mV)" : "USB-C / Waiting", palette: p)
                    telemetryRow("Wi-Fi Signal", st.rssi != 0 ? "\(st.rssi) dBm" : "Direct / Standby", palette: p)
                    telemetryRow("Firmware", "v\(st.fwVersion)", palette: p)
                    telemetryRow("Seed Tray", st.seedLow ? "Low — Refill Soon" : "OK", palette: p)
                    telemetryRow("Active AI Gate", "≥ \(confPct)%", palette: p)
                    telemetryRow("Frames Filtered", "\(st.rejectedCount)", palette: p)
                    telemetryRow("Last Contact", st.lastSeen > 0 ? Date(timeIntervalSince1970: st.lastSeen).formatted(date: .abbreviated, time: .shortened) : "Never", palette: p)

                    HStack(spacing: 8) {
                        Button {
                            Task { await store.queueRemoteSnapshot() }
                        } label: {
                            Label(st.snapshotRequested ? "Snapshot Queued" : "Queue Wi-Fi Snapshot", systemImage: "camera.metering.center.weighted")
                                .font(.system(size: 13.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(networkGuard.canRemoteControlActiveFeeder ? p.accent : p.surfaceAlt)
                                .foregroundColor(networkGuard.canRemoteControlActiveFeeder ? .white : p.inkSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                        }
                        .disabled(!networkGuard.canRemoteControlActiveFeeder)

                        if flags.phoneCameraCapture {
                            Button {
                                store.isPhoneCameraOpen = true
                            } label: {
                                Label("Phone Cam", systemImage: "camera.fill")
                                    .font(.system(size: 13, weight: .bold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 11)
                                    .background(p.surfaceAlt)
                                    .foregroundColor(p.ink)
                                    .overlay(RoundedRectangle(cornerRadius: 11).stroke(p.border, lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 11))
                            }
                        }
                    }
                    .padding(.top, 6)

                    if !networkGuard.canRemoteControlActiveFeeder {
                        Text("🔒 Remote camera controls are disabled while away from your home Wi-Fi so only local-network devices can be operated.")
                            .font(.system(size: 11.5))
                            .foregroundColor(p.inkSoft)
                    }
                }
                .padding(16)
                .background(p.surface)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: p.shadowColor, radius: 10, x: 0, y: 4)

                // 3. AI Filter, Day/Night Cycle & App Preferences Panel
                VStack(alignment: .leading, spacing: 14) {
                    Text("AI Filter & App Preferences")
                        .font(SanctuaryFont.serif(19, weight: .bold))
                        .foregroundColor(p.ink)
                    Text("Tune your accuracy threshold, automatic Day/Night cycle, and sample showcase.")
                        .font(.system(size: 13))
                        .foregroundColor(p.inkSoft)

                    // Confidence Threshold Slider
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Minimum Bird Match Threshold")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(p.inkSoft)
                            Spacer()
                            Text("\(confPct)%")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(p.ink)
                        }
                        Slider(value: $store.minConfidencePct, in: 50...98, step: 1)
                            .tint(p.accent)
                    }

                    // Appearance Schedule (Day/Night Cycle!)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Day & Night Cycle Schedule")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundColor(p.inkSoft)

                        Picker("Appearance Schedule", selection: $theme.schedule) {
                            ForEach(AppearanceSchedule.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .onChange(of: theme.schedule) { _, newMode in
                            Task { await store.pushPreferencesPatch(["theme_mode": newMode.rawValue]) }
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(p.bg)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    // Country & State Geofence
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Country (ISO3)")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(p.inkSoft)
                            TextField("USA", text: $store.countryIso3)
                                .textInputAutocapitalization(.characters)
                                .padding(10)
                                .background(p.bg)
                                .foregroundColor(p.ink)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("State / Region")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(p.inkSoft)
                            TextField("NC", text: $store.admin1Region)
                                .textInputAutocapitalization(.characters)
                                .padding(10)
                                .background(p.bg)
                                .foregroundColor(p.ink)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }

                    // Hardware Cooldown
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Hardware Perch Cooldown (seconds)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(p.inkSoft)
                        TextField("30", text: $cooldownText)
                            .keyboardType(.numberPad)
                            .padding(10)
                            .background(p.bg)
                            .foregroundColor(p.ink)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .onChange(of: cooldownText) { _, val in
                                if let parsed = Int(val) {
                                    store.cooldownSec = max(10, min(600, parsed))
                                }
                            }
                    }

                    Button {
                        Task { await store.saveFeederSettings() }
                    } label: {
                        Text("Save AI & Feeder Settings")
                            .font(.system(size: 14, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(p.accent)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 11))
                    }

                    // Sample Showcase Toggle
                    Toggle(isOn: Binding(
                        get: { store.showcaseActive },
                        set: { store.setShowcaseEnabled($0) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Sample Birds Showcase")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(p.ink)
                            Text("Auto-hides once a real photo or bird song is saved")
                                .font(.system(size: 11.5))
                                .foregroundColor(p.inkSoft)
                        }
                    }
                    .tint(p.accent)
                    .padding(12)
                    .background(p.surfaceAlt)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    // Replay Guided Tour & Open 3D Model
                    VStack(spacing: 8) {
                        Button {
                            store.replayTour()
                        } label: {
                            Text("✨ Replay Spotlight Guided Tour")
                                .font(.system(size: 13.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(p.surfaceAlt)
                                .foregroundColor(p.ink)
                                .overlay(RoundedRectangle(cornerRadius: 11).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                        }

                        Button {
                            withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
                                store.is3DShowcaseOpen = true
                            }
                        } label: {
                            Text("🐦 Open Interactive 3D Birdhouse & Bird Model")
                                .font(.system(size: 13.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(p.brand)
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                        }
                    }
                }
                .padding(16)
                .background(p.surface)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: p.shadowColor, radius: 10, x: 0, y: 4)
                .tourTarget(.settingsPanel)

                // 3.5. Native Bird Alerts & Push Notifications (APNs)
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Bird Alerts & Push Notifications")
                                .font(SanctuaryFont.serif(19, weight: .bold))
                                .foregroundColor(p.ink)
                            Text("Get notified the instant a verified bird lands on your feeder, with Quiet Hours synced to your account.")
                                .font(.system(size: 12.5))
                                .foregroundColor(p.inkSoft)
                        }
                        Spacer()
                        Image(systemName: pushManager.authorizationStatus == .authorized ? "bell.badge.fill" : "bell.slash")
                            .font(.system(size: 22))
                            .foregroundColor(pushManager.authorizationStatus == .authorized ? p.sageInk : p.amber)
                    }

                    HStack {
                        Text(pushManager.lastRegistrationStatus)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(pushManager.apnsDeviceToken.isEmpty ? p.warnInk : p.sageInk)
                        Spacer()
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(pushManager.apnsDeviceToken.isEmpty ? p.warnBg : p.sageBg)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                    Toggle(isOn: Binding(
                        get: { pushManager.pushEnabled && pushManager.authorizationStatus == .authorized },
                        set: { enabled in
                            if enabled {
                                Task {
                                    await pushManager.requestPermissionAndRegister()
                                    await store.pushPreferencesPatch(["push_enabled": true])
                                }
                            } else {
                                pushManager.pushEnabled = false
                                Task { await store.pushPreferencesPatch(["push_enabled": false]) }
                            }
                        }
                    )) {
                        Text("Enable Instant Bird Sighting Alerts")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(p.ink)
                    }
                    .tint(p.accent)

                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Quiet Start")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(p.inkSoft)
                            Picker("Quiet Start", selection: $pushManager.quietStartHour) {
                                ForEach(0..<24, id: \.self) { hr in
                                    Text(formatHour(hr)).tag(hr)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(p.bg)
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(p.border, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                            .onChange(of: pushManager.quietStartHour) { _, val in
                                Task {
                                    await store.pushPreferencesPatch(["quiet_start_hour": val])
                                    await store.registerPushTokenEverywhere()
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Quiet End")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(p.inkSoft)
                            Picker("Quiet End", selection: $pushManager.quietEndHour) {
                                ForEach(0..<24, id: \.self) { hr in
                                    Text(formatHour(hr)).tag(hr)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(p.bg)
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(p.border, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                            .onChange(of: pushManager.quietEndHour) { _, val in
                                Task {
                                    await store.pushPreferencesPatch(["quiet_end_hour": val])
                                    await store.registerPushTokenEverywhere()
                                }
                            }
                        }
                    }

                    Button {
                        Task {
                            let msg = await pushManager.sendTestBirdAlert(
                                accountServerURL: auth.accountServerURL,
                                bearerToken: auth.sessionToken
                            )
                            store.showToast(msg)
                        }
                    } label: {
                        Label("Send Test Bird Notification", systemImage: "bell.and.waves.left.and.right.fill")
                            .font(.system(size: 13.5, weight: .bold))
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
                .shadow(color: p.shadowColor, radius: 10, x: 0, y: 4)

                // 3.6. Seasonal & NC/MN/Biome Themes + Apple Watch Companion Panel (Dev-Gated!)
                if flags.devBiomeThemes || flags.devWatchStyles {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Seasonal & Location Biome Themes")
                                    .font(SanctuaryFont.serif(19, weight: .bold))
                                    .foregroundColor(p.ink)
                                Text("NC & MN centric biomes + National Parks, ≤10 mi Ocean/Superior, Swamps/Sax-Zim Bog & AZ Desert.")
                                    .font(.system(size: 12.5))
                                    .foregroundColor(p.inkSoft)
                            }
                            Spacer()
                            Text(theme.effectiveBiome.emoji)
                                .font(.system(size: 24))
                        }

                        if flags.devBiomeThemes {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Location Biome")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(p.inkSoft)
                                Picker("Location Biome", selection: $theme.selectedBiome) {
                                    ForEach(SanctuaryBiome.allCases) { b in
                                        Text("\(b.emoji) \(b.displayName)").tag(b)
                                    }
                                }
                                .pickerStyle(.menu)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(p.bg)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                Text("Season Palette")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(p.inkSoft)
                                Picker("Season Palette", selection: $theme.selectedSeason) {
                                    ForEach(SanctuarySeason.allCases) { s in
                                        Text("\(s.emoji) \(s.label)").tag(s)
                                    }
                                }
                                .pickerStyle(.menu)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(p.bg)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }

                            HStack(spacing: 8) {
                                Button {
                                    theme.selectedBiome = .auto
                                    theme.requestLocationBiomeRefresh()
                                    store.showToast("Checking GPS biome (NC/MN/10-mi Coast/Park)...")
                                } label: {
                                    Label("Detect My Biome", systemImage: "location.fill")
                                        .font(.system(size: 12.5, weight: .bold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background(p.sageBg)
                                        .foregroundColor(p.sageInk)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }

                                Text("Now: \(theme.detectedLocationLabel)")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(p.inkSoft)
                                    .lineLimit(1)
                            }
                        }

                        if flags.devWatchStyles {
                            Divider().overlay(p.border)
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Apple Watch Companion Style")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundColor(p.ink)
                                    Text(watchBridge.isPaired
                                         ? (watchBridge.isReachable ? "⌚️ Apple Watch Connected & Live" : "⌚️ Apple Watch Paired (Background Sync)")
                                         : "⌚️ Syncs with AvianLens Watch App & Complications")
                                        .font(.system(size: 11.5))
                                        .foregroundColor(p.inkSoft)
                                }
                                Spacer()
                            }

                            Picker("Watch Style", selection: $theme.watchStyle) {
                                ForEach(WatchStylePack.allCases) { st in
                                    Text(st.title).tag(st)
                                }
                            }
                            .pickerStyle(.segmented)
                        }

                        Text("💡 Control Center Shortcut: Swipe down to Control Center → Tap '+' → Add 'Catch Bird Song' for instant 1-tap scanning.")
                            .font(.system(size: 11.5))
                            .foregroundColor(p.inkSoft)
                    }
                    .padding(16)
                    .background(p.surface)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .shadow(color: p.shadowColor, radius: 10, x: 0, y: 4)
                }

                // 4. Separate Dev / TestFlight Beta Bench & Feature Flags Section (Strictly excluded in App Store Production!)
                if flags.isDevOrBetaBuild {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(flags.isTestFlightBuild && !flags.isDebugAppBuild ? "Beta Lab & Feature Flags" : "Dev Bench & Feature Flags")
                                .font(SanctuaryFont.serif(18, weight: .bold))
                                .foregroundColor(p.ink)
                            Spacer()
                            Text(flags.isTestFlightBuild && !flags.isDebugAppBuild ? "TESTFLIGHT" : "DEV ONLY")
                                .font(.system(size: 10, weight: .heavy))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color(hex: 0x7C3AED))
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                        }
                        Text("Separate development tools & Prod/App flag controls. USB Bench Snap is strictly disabled in Release/Prod builds.")
                            .font(.system(size: 12))
                            .foregroundColor(p.inkSoft)

                        if flags.usbSnapBench {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("🔌 ESP32-S3 Direct USB-C Snap (iPhone-Safe)")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundColor(p.ink)
                                Text(store.devUSBStatusText)
                                    .font(.system(size: 12))
                                    .foregroundColor(p.inkSoft)

                                HStack(spacing: 8) {
                                    Button {
                                        Task { await store.triggerUSBSnap() }
                                    } label: {
                                        Label("Dev USB Snap", systemImage: "cable.connector")
                                            .font(.system(size: 13, weight: .bold))
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 10)
                                            .background(p.accent)
                                            .foregroundColor(.white)
                                            .clipShape(RoundedRectangle(cornerRadius: 10))
                                    }
                                    .disabled(!networkGuard.canRemoteControlActiveFeeder)

                                    Button("Check USB") {
                                        Task { await store.refreshDevUSBPorts() }
                                    }
                                    .font(.system(size: 12.5, weight: .bold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .background(p.surfaceAlt)
                                    .foregroundColor(p.ink)
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                            }
                            .padding(12)
                            .background(p.surfaceAlt)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(p.accent.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        // Live Dev Feature Flag Toggles (OFF in Prod, ON in Dev)
                        VStack(alignment: .leading, spacing: 8) {
                            Text("EXPERIMENTAL DEV FLAGS (OFF IN PROD)")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(p.inkSoft)

                            devFlagToggle("Prime Birding Activity Forecast", key: "dev_activity_forecast", value: flags.devActivityForecast, palette: p)
                            devFlagToggle("Species Rarity & Discovery XP Badges", key: "dev_rarity_badges", value: flags.devRarityBadges, palette: p)
                            devFlagToggle("Look-Alike Species Compare Helper", key: "dev_species_compare", value: flags.devSpeciesCompare, palette: p)
                            devFlagToggle("3D CAD Blueprint Drawing Mode", key: "dev_cad_blueprint", value: flags.devCadBlueprint, palette: p)
                            devFlagToggle("Seasonal & NC/MN Biome Themes", key: "dev_biome_themes", value: flags.devBiomeThemes, palette: p)
                            devFlagToggle("Apple Watch Upgradeable Styles", key: "dev_watch_styles", value: flags.devWatchStyles, palette: p)
                            devFlagToggle("Regional Bird Schedules & 3% Alerts", key: "dev_bird_schedules", value: flags.devBirdSchedules, palette: p)
                            if flags.isDebugAppBuild {
                                devFlagToggle("USB Bench Snap (Dev Only)", key: "usb_snap_bench", value: flags.usbSnapBench, palette: p)
                            }
                            devFlagToggle("Phone Camera Capture (Prod + App)", key: "phone_camera_capture", value: flags.phoneCameraCapture, palette: p)
                            devFlagToggle("Bird Song Catcher (Prod + App)", key: "bird_song_catcher", value: flags.birdSongCatcher, palette: p)
                            devFlagToggle("Account & Google SSO (Prod + App)", key: "google_sso_auth", value: flags.googleSSOAuth, palette: p)
                            devFlagToggle("3D Birdhouse & Bird Model (Prod + App)", key: "showcase_3d_model", value: flags.showcase3DModel, palette: p)
                        }

                        Divider().overlay(p.border)

                        // Interactive A/B Experiment Variant Switcher
                        VStack(alignment: .leading, spacing: 8) {
                            Text("A/B EXPERIMENT VARIANTS (LIVE SWITCH)")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(p.inkSoft)

                            abVariantRow("Forecast Style", key: "forecast_card_style", descA: "Dawn/Dusk Banner", descB: "6-Hr Strip + Seed ETA", palette: p)
                            abVariantRow("Rarity Badge", key: "rarity_badge_style", descA: "Subtle Rarity Pill", descB: "Gold XP + Points", palette: p)
                            abVariantRow("Species Compare", key: "compare_layout", descA: "Look-Alike Hint", descB: "Field-Mark Checklist", palette: p)
                            abVariantRow("3D CAD Default", key: "cad_default_view", descA: "Printed Studio", descB: "CAD Blueprint", palette: p)
                            abVariantRow("Biome Theme Bar", key: "biome_theme_badge", descA: "Compact Pill", descB: "Location Ribbon", palette: p)
                            abVariantRow("Watch Default Style", key: "watch_default_style", descA: "Field Compass", descB: "Trail Instrument", palette: p)
                            abVariantRow("Bird Schedule Card", key: "schedule_card_style", descA: "Active Carousel", descB: "Inline 3% Alerts", palette: p)
                            abVariantRow("Confidence Pill", key: "confidence_display", descA: "Numeric % Pill", descB: "Verified High Tier", palette: p)
                            abVariantRow("Feed Layout", key: "feed_layout", descA: "Editorial Grid", descB: "Wide Showcase", palette: p)

                            Button {
                                showABMetricsSheet = true
                                loadingABSummary = true
                                Task {
                                    abSummary = await flags.fetchExperimentsSummary(baseURL: auth.accountServerURL)
                                    loadingABSummary = false
                                }
                            } label: {
                                Label("View Live A/B Conversion Metrics", systemImage: "chart.bar.xaxis")
                                    .font(.system(size: 13, weight: .bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Color(hex: 0x7C3AED).opacity(0.14))
                                    .foregroundColor(Color(hex: 0x7C3AED))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: 0x7C3AED).opacity(0.45), lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .padding(.top, 4)
                        }
                    }
                    .padding(16)
                    .background(p.surface)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(hex: 0x7C3AED).opacity(0.45), lineWidth: 1.2))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .task {
                        await store.refreshDevUSBPorts()
                    }
                }
            }
            .padding(14)
        }
        .scrollDisabled(store.tourOpen)
        .onAppear {
            cooldownText = "\(store.cooldownSec)"
        }
        .sheet(isPresented: $showManualPairAlert) {
            manualLocalPairSheet(palette: p)
        }
        .sheet(isPresented: $showABMetricsSheet) {
            abMetricsSheet(palette: p)
        }
    }

    private func formatHour(_ hr: Int) -> String {
        let h = hr % 12 == 0 ? 12 : hr % 12
        return "\(h):00 \(hr < 12 ? "AM" : "PM")"
    }

    private func devFlagToggle(_ label: String, key: String, value: Bool, palette p: SanctuaryPalette) -> some View {
        Toggle(isOn: Binding(
            get: { value },
            set: { flags.setDevOverride(key, enabled: $0) }
        )) {
            Text(label)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(p.ink)
        }
        .tint(Color(hex: 0x7C3AED))
    }

    private func abVariantRow(
        _ title: String,
        key: String,
        descA: String,
        descB: String,
        palette p: SanctuaryPalette
    ) -> some View {
        let current = flags.variant(for: key)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(p.ink)
                Text(current == "A" ? "A: \(descA)" : "B: \(descB)")
                    .font(.system(size: 11.5))
                    .foregroundColor(p.inkSoft)
            }
            Spacer()
            Button {
                flags.flipDevVariant(key)
            } label: {
                Text("Variant \(current)")
                    .font(.system(size: 11.5, weight: .heavy))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(current == "B" ? Color(hex: 0x7C3AED) : p.surfaceAlt)
                    .foregroundColor(current == "B" ? .white : p.ink)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: 0x7C3AED).opacity(0.5), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(p.surfaceAlt.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func abMetricsSheet(palette p: SanctuaryPalette) -> some View {
        let keys = [
            ("forecast_card_style", "Prime Birding Forecast"),
            ("rarity_badge_style", "Species Rarity & XP"),
            ("compare_layout", "Look-Alike Compare"),
            ("cad_default_view", "3D CAD Default View"),
            ("biome_theme_badge", "Biome Theme Header"),
            ("watch_default_style", "Apple Watch Default Style"),
            ("schedule_card_style", "Bird Schedule & 3% Alerts"),
            ("confidence_display", "Confidence Badge"),
            ("feed_layout", "Feed Layout")
        ]
        return NavigationStack {
            List {
                Section("Visitor & Session") {
                    LabeledContent("Visitor ID", value: flags.visitorId)
                    LabeledContent("Server Env", value: abSummary?.env ?? flags.serverEnv)
                    if let total = abSummary?.totalEvents {
                        LabeledContent("Backend Tracked Events", value: "\(total)")
                    }
                }
                Section("Live A/B Breakdown") {
                    if loadingABSummary {
                        ProgressView("Fetching /api/v1/experiments/summary...")
                    } else {
                        ForEach(keys, id: \.0) { expKey, title in
                            let serverBucket = abSummary?.experiments?[expKey]
                            let aServer = serverBucket?["A"]?.events ?? 0
                            let bServer = serverBucket?["B"]?.events ?? 0
                            let aLocal = flags.localEventCounts["\(expKey):A"] ?? 0
                            let bLocal = flags.localEventCounts["\(expKey):B"] ?? 0
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(title).font(.headline)
                                    Spacer()
                                    Text("Active: \(flags.variant(for: expKey))")
                                        .font(.caption.bold())
                                        .foregroundColor(Color(hex: 0x7C3AED))
                                }
                                Text("Variant A: \(aServer) server · \(aLocal) this session")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text("Variant B: \(bServer) server · \(bLocal) this session")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .navigationTitle("Live A/B Metrics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { showABMetricsSheet = false }
                }
            }
        }
    }

    private func telemetryRow(_ key: String, _ value: String, palette p: SanctuaryPalette) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(key)
                    .font(.system(size: 13.5))
                    .foregroundColor(p.inkSoft)
                Spacer()
                Text(value)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(p.ink)
            }
            .padding(.vertical, 8)
            Divider().overlay(p.border)
        }
    }

    private func manualLocalPairSheet(palette p: SanctuaryPalette) -> some View {
        NavigationStack {
            Form {
                Section("Discovered on This Local Wi-Fi") {
                    ForEach(networkGuard.discoveredHubs) { hub in
                        Button {
                            newHubURL = hub.baseURL
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(hub.name).foregroundColor(p.ink)
                                    Text(hub.baseURL).font(.caption).foregroundColor(p.inkSoft)
                                }
                                Spacer()
                                if newHubURL == hub.baseURL {
                                    Image(systemName: "checkmark").foregroundColor(p.accent)
                                }
                            }
                        }
                    }
                }

                Section("Authorize Specific Local Feeder") {
                    TextField("Friendly Name (e.g. Deck Feeder)", text: $newDisplayName)
                    TextField("Feeder Device ID (e.g. feeder-01)", text: $newDeviceId)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Local Hub URL (avianlens.local or 192.168.x.x)", text: $newHubURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    SecureField("Hub API Key", text: $newApiKey)
                }

                if let err = manualPairError {
                    Section {
                        Text(err)
                            .foregroundColor(.red)
                            .font(.footnote)
                    }
                }

                Section {
                    Text("Only private local-network URLs (.local, 192.168.x.x, 10.x.x.x, 172.16–31.x.x) are allowed. External/WAN addresses are blocked automatically.")
                        .font(.footnote)
                        .foregroundColor(p.inkSoft)
                }
            }
            .navigationTitle("Add Local Feeder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showManualPairAlert = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Authorize") {
                        do {
                            try networkGuard.pairFeeder(
                                deviceId: newDeviceId,
                                displayName: newDisplayName,
                                hubURL: newHubURL,
                                apiKey: newApiKey
                            )
                            manualPairError = nil
                            showManualPairAlert = false
                            Task { await store.refreshAll() }
                        } catch {
                            manualPairError = error.localizedDescription
                        }
                    }
                }
            }
        }
    }
}
