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
    @State private var useCloudHubMode = true
    @State private var newDeviceId = "feeder-4480"
    @State private var newDisplayName = "Backyard Feeder"
    @State private var newHubURL = LocalNetworkGuard.defaultCloudHubURL
    @State private var newApiKey = ""
    @State private var manualPairError: String?
    @State private var showLegalSheet = false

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

                        if networkGuard.pairedFeeders.isEmpty {
                            Text("No feeder paired yet. Tap Pair Feeder or Add Local below to connect an optional ESP32-S3 feeder on your home Wi-Fi.")
                                .font(.system(size: 12))
                                .foregroundColor(p.inkSoft)
                                .padding(11)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(p.surfaceAlt)
                                .overlay(RoundedRectangle(cornerRadius: 11).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                        } else {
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

                                    Button {
                                        networkGuard.toggleFavoriteFeeder(feeder)
                                        store.showToast(!feeder.isFavorite ? "⭐ \(feeder.displayName) is now your Home Live Feed" : "Removed \(feeder.displayName) from Favorites")
                                    } label: {
                                        Image(systemName: feeder.isFavorite ? "star.fill" : "star")
                                            .font(.system(size: 14))
                                            .foregroundColor(feeder.isFavorite ? Color(hex: 0xF59E0B) : p.inkSoft)
                                    }
                                    .accessibilityLabel(feeder.isFavorite ? "Unfavorite \(feeder.displayName)" : "Favorite \(feeder.displayName)")

                                    Button {
                                        networkGuard.removePairedFeeder(feeder)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 13))
                                            .foregroundColor(p.accent)
                                    }
                                    .accessibilityLabel("Remove \(feeder.displayName)")
                                }
                                .padding(11)
                                .background(isSelected ? p.accent.opacity(0.10) : p.surfaceAlt)
                                .overlay(RoundedRectangle(cornerRadius: 11).stroke(isSelected ? p.accent : p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                            }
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
                            showManualPairAlert = true
                        } label: {
                            Label("Add Feeder", systemImage: "plus")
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

                    telemetryRow("Active Device", networkGuard.activeFeeder?.deviceId ?? "None Paired", palette: p)
                    telemetryRow("Connection", st.online ? (LocalNetworkGuard.isOfficialAvianLensCloudURL(networkGuard.activeHubURL) ? "Online (AvianLens Cloud)" : "Online (Local Wi-Fi)") : (store.hubConnected ? "Deep Sleep / Bench" : "Hub Unreachable"), palette: p)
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

                    HStack(spacing: 8) {
                        Button {
                            store.openLiveFeed()
                        } label: {
                            Label("Watch Live Feeder Feed", systemImage: "video.fill")
                                .font(.system(size: 13, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(p.surfaceAlt)
                                .foregroundColor(p.ink)
                                .overlay(RoundedRectangle(cornerRadius: 11).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                        }
                    }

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

                // 3.6. Seasonal & Location Biome Themes + Apple Watch Companion Panel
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

                #if DEV_APP
                // 4. Compact Launcher for Dedicated A/B Testing & Feature Flags Switchboard (AvianLensDev only)
                if flags.isDevOrBetaBuild && flags.devABSwitchboard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("A/B Testing & Feature Flags")
                                    .font(SanctuaryFont.serif(18, weight: .bold))
                                    .foregroundColor(p.ink)
                                Text("Flip A/B variants, toggle Dev flags, and inspect live metrics in a dedicated view (also 1 tap from 🧪 in the top bar).")
                                    .font(.system(size: 12))
                                    .foregroundColor(p.inkSoft)
                            }
                            Spacer()
                            Text("DEV")
                                .font(.system(size: 10, weight: .heavy))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color(hex: 0x7C3AED))
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                        }

                        Button {
                            store.isABLabOpen = true
                        } label: {
                            Label("Open A/B Switchboard & Flags", systemImage: "slider.horizontal.3")
                                .font(.system(size: 13.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Color(hex: 0x7C3AED))
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                        }
                    }
                    .padding(16)
                    .background(p.surface)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(hex: 0x7C3AED).opacity(0.45), lineWidth: 1.2))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                #endif

                // 5. Privacy, GDPR, Security & Legal Disclaimers Card (Always visible in Prod & Dev!)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Privacy, Security & Legal")
                                .font(SanctuaryFont.serif(18, weight: .bold))
                                .foregroundColor(p.ink)
                            Text("GDPR & CCPA data rights, LAN-only security, AI/wildlife disclaimers, data export & account deletion.")
                                .font(.system(size: 12))
                                .foregroundColor(p.inkSoft)
                        }
                        Spacer()
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 22))
                            .foregroundColor(p.sageInk)
                    }

                    Button {
                        showLegalSheet = true
                    } label: {
                        Label("View Privacy, Security & Legal (\(AppVersion.displayLabel))", systemImage: "doc.text.magnifyingglass")
                            .font(.system(size: 13, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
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
        .sheet(isPresented: $showLegalSheet) {
            LegalPrivacySheet()
        }
    }

    private func formatHour(_ hr: Int) -> String {
        let h = hr % 12 == 0 ? 12 : hr % 12
        return "\(h):00 \(hr < 12 ? "AM" : "PM")"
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
                Section("Connection Mode") {
                    Picker("Backend", selection: $useCloudHubMode) {
                        Text("AvianLens Cloud (Render)").tag(true)
                        Text("Local Home Hub").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: useCloudHubMode) { _, isCloud in
                        newHubURL = isCloud ? LocalNetworkGuard.defaultCloudHubURL : "http://avianlens.local:8000"
                    }
                }

                if !useCloudHubMode {
                    Section {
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

                        Button {
                            networkGuard.startLocalDiscovery()
                        } label: {
                            HStack(spacing: 8) {
                                if networkGuard.isScanningLAN {
                                    ProgressView()
                                } else {
                                    Image(systemName: "bonjour")
                                }
                                Text(networkGuard.isScanningLAN ? "Scanning Local Wi-Fi..." : "Scan Local Network")
                            }
                        }
                        .disabled(networkGuard.isScanningLAN)
                    } header: {
                        Text("Discovered on This Local Wi-Fi")
                    }
                }

                Section("Authorize Feeder") {
                    TextField("Friendly Name (e.g. Deck Feeder)", text: $newDisplayName)
                    TextField("Feeder Device ID (e.g. feeder-4480)", text: $newDeviceId)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Backend URL", text: $newHubURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    SecureField("Feeder API Key", text: $newApiKey)
                }

                if let err = manualPairError {
                    Section {
                        Text(err)
                            .foregroundColor(.red)
                            .font(.footnote)
                    }
                }

                Section {
                    Text("Allows official AvianLens HTTPS Cloud (avianlens-prod.onrender.com) or private local-network URLs (.local, 192.168.x.x, 10.x.x.x). Arbitrary public hosts are blocked automatically.")
                        .font(.footnote)
                        .foregroundColor(p.inkSoft)
                }
            }
            .navigationTitle("Add Feeder")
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
