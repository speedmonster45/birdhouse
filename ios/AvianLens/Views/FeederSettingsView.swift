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
    @State private var newApiKey = AppEnvironment.isDevApp ? "dev-feeder-key" : ""
    @State private var manualPairError: String?
    @State private var showLegalSheet = false

    var body: some View {
        let p = theme.palette
        let st = store.feederStatus
        let confPct = Int(store.minConfidencePct.rounded())

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ParallaxScrollTracker()

                // 1. Solar, Battery & Feeder Health (Top Priority on the Feeder Tab!)
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Solar & Feeder Health")
                                .font(SanctuaryFont.serif(19, weight: .bold))
                                .foregroundColor(p.ink)
                            Text("Live solar charging, battery, Wi-Fi signal, and firmware OTA status.")
                                .font(.system(size: 12.5))
                                .foregroundColor(p.inkSoft)
                        }
                        Spacer()
                        Image(systemName: st.hasValidBattery
                              ? (st.solarCharging ? "sun.max.fill" : "battery.75percent")
                              : "bolt.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(st.solarCharging ? Color(hex: 0xF59E0B) : (st.online ? p.sageInk : p.inkSoft))
                    }

                    // Visual Solar & Battery Meter Strip
                    solarPowerBanner(status: st, palette: p)

                    // Concise, non-duplicated hardware telemetry rows
                    telemetryRow("Active Device", networkGuard.activeFeeder?.deviceId ?? "None Paired", palette: p)
                    telemetryRow(
                        "Connection",
                        st.online
                            ? (LocalNetworkGuard.isOfficialAvianLensCloudURL(networkGuard.activeHubURL) ? "Online (AvianLens Cloud)" : "Online (Local Wi-Fi)")
                            : (store.hubConnected ? "Solar Sleep / Standby" : "Hub Unreachable"),
                        palette: p
                    )
                    telemetryRow("Wi-Fi Signal", st.rssi != 0 ? "\(st.rssi) dBm" : "Standby", palette: p)
                    telemetryRow("Seed Tray", st.seedLow ? "Low — Refill Soon" : "OK", palette: p)

                    // Firmware Row with 1-Tap Over-the-Internet OTA Check
                    VStack(spacing: 0) {
                        HStack(spacing: 8) {
                            Text("Firmware")
                                .font(.system(size: 13.5))
                                .foregroundColor(p.inkSoft)
                            Spacer()
                            Text("v\(st.fwVersion)")
                                .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                                .foregroundColor(p.ink)
                            Button {
                                Task { await store.checkForFeederFirmwareUpdate() }
                            } label: {
                                HStack(spacing: 4) {
                                    if store.isCheckingOta {
                                        ProgressView().scaleEffect(0.65)
                                    } else {
                                        Image(systemName: "arrow.triangle.2.circlepath")
                                            .font(.system(size: 10.5, weight: .bold))
                                    }
                                    Text(store.isCheckingOta ? "Checking" : "Check OTA")
                                        .font(.system(size: 11, weight: .bold))
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(p.sageBg)
                                .foregroundColor(p.sageInk)
                                .clipShape(Capsule())
                            }
                            .disabled(store.isCheckingOta)
                        }
                        .padding(.vertical, 8)
                        Divider().overlay(p.border)
                    }

                    telemetryRow(
                        "Last Contact",
                        st.lastSeen > 0 ? Date(timeIntervalSince1970: st.lastSeen).formatted(date: .abbreviated, time: .shortened) : "Never",
                        palette: p
                    )

                    Button {
                        Task { await store.queueRemoteSnapshot() }
                    } label: {
                        Label(
                            st.snapshotRequested ? "Check-In Snapshot Queued" : "Queue Remote Check-In Photo",
                            systemImage: "camera.metering.center.weighted"
                        )
                        .font(.system(size: 13.5, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(networkGuard.canRemoteControlActiveFeeder ? p.accent : p.surfaceAlt)
                        .foregroundColor(networkGuard.canRemoteControlActiveFeeder ? .white : p.inkSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 11))
                    }
                    .disabled(!networkGuard.canRemoteControlActiveFeeder)
                    .padding(.top, 4)

                    if !networkGuard.canRemoteControlActiveFeeder {
                        Text("Pair a feeder below to queue remote snapshots and sync feeder settings.")
                            .font(.system(size: 11.5))
                            .foregroundColor(p.inkSoft)
                    }
                }
                .padding(16)
                .background(p.surface)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: p.shadowColor, radius: 10, x: 0, y: 4)

                // 2. Paired Feeders & Wi-Fi Setup Panel
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Paired Feeders & Wi-Fi")
                                .font(SanctuaryFont.serif(19, weight: .bold))
                                .foregroundColor(p.ink)
                            Text("Stream live video on home Wi-Fi and sync cloud photos & solar status anywhere.")
                                .font(.system(size: 12.5))
                                .foregroundColor(p.inkSoft)
                        }
                        Spacer()
                        Image(systemName: networkGuard.isOnWiFi ? "wifi" : "icloud.fill")
                            .font(.system(size: 20))
                            .foregroundColor(networkGuard.isOnWiFi ? p.sageInk : Color(hex: 0x38BDF8))
                    }

                    // Live Network Status Pill
                    HStack(spacing: 8) {
                        Circle()
                            .fill(networkGuard.isOnWiFi ? Color(hex: 0x4ADE80) : Color(hex: 0x38BDF8))
                            .frame(width: 9, height: 9)
                        Text(networkGuard.connectionSummary)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(networkGuard.isOnWiFi ? p.sageInk : p.ink)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(networkGuard.isOnWiFi ? p.sageBg : p.surfaceAlt)
                    .clipShape(RoundedRectangle(cornerRadius: 11))

                    // Paired Feeders List
                    VStack(alignment: .leading, spacing: 8) {
                        Text("PAIRED FEEDERS (\(networkGuard.pairedFeeders.count))")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(p.inkSoft)

                        if networkGuard.pairedFeeders.isEmpty {
                            Text("No feeder paired yet. Tap Pair Feeder below to connect your XIAO ESP32-S3 over Bluetooth or Wi-Fi.")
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
                                                Text("\(feeder.deviceId) • \(feeder.lastVerifiedLocalIP ?? feeder.hubURL)")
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
                            Label("Add", systemImage: "plus")
                                .font(.system(size: 13, weight: .bold))
                                .padding(.horizontal, 14)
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

                // 3. AI Detection & Hardware Capture Settings
                VStack(alignment: .leading, spacing: 14) {
                    Text("AI Detection & Capture")
                        .font(SanctuaryFont.serif(19, weight: .bold))
                        .foregroundColor(p.ink)
                    Text("Tune your bird match gate, regional species geofence, and perch cooldown.")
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
                }
                .padding(16)
                .background(p.surface)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: p.shadowColor, radius: 10, x: 0, y: 4)
                .tourTarget(.settingsPanel)

                // 4. Bird Alerts & Push Notifications (APNs)
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Bird Alerts & Quiet Hours")
                                .font(SanctuaryFont.serif(19, weight: .bold))
                                .foregroundColor(p.ink)
                            Text("Instant notifications when a verified bird lands on your feeder.")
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

                // 5. Appearance, Biomes & Apple Watch (Single Unified Theme Panel)
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Appearance, Biomes & Watch")
                                .font(SanctuaryFont.serif(19, weight: .bold))
                                .foregroundColor(p.ink)
                            Text("Customize Day/Night schedule, seasonal biome backdrop, and Apple Watch style.")
                                .font(.system(size: 12.5))
                                .foregroundColor(p.inkSoft)
                        }
                        Spacer()
                        Text(theme.effectiveBiome.emoji)
                            .font(.system(size: 24))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Day & Night Cycle Schedule")
                            .font(.system(size: 12, weight: .bold))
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
                        .padding(.vertical, 8)
                        .background(p.bg)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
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
                                store.showToast("Checking GPS biome...")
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
                                    .font(.system(size: 14.5, weight: .bold))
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
                }
                .padding(16)
                .background(p.surface)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: p.shadowColor, radius: 10, x: 0, y: 4)

                // 6. Compact Account, Tour, Dev & Legal Links (Replaces redundant full-size TopBar duplicate cards)
                VStack(alignment: .leading, spacing: 0) {
                    if flags.googleSSOAuth {
                        compactActionRow(
                            icon: auth.isSignedIn ? "person.crop.circle.badge.checkmark" : "person.crop.circle",
                            iconColor: auth.isSignedIn ? p.sageInk : p.accent,
                            title: auth.isSignedIn ? "Account (\(auth.currentUser?.displayName ?? "Signed In"))" : "Sign In / Sync Account",
                            subtitle: auth.currentUser?.email ?? "Sync Life List across iPhone, Watch & Web",
                            palette: p
                        ) {
                            store.isAccountSheetOpen = true
                        }
                        Divider().overlay(p.border)
                    }

                    compactActionRow(
                        icon: "sparkles",
                        iconColor: p.amber,
                        title: "Replay Spotlight Guided Tour",
                        subtitle: "Walk through key sanctuary & Song Catch features",
                        palette: p
                    ) {
                        store.replayTour()
                    }
                    Divider().overlay(p.border)

                    #if DEV_APP
                    if flags.isDevOrBetaBuild && flags.devABSwitchboard {
                        compactActionRow(
                            icon: "slider.horizontal.3",
                            iconColor: Color(hex: 0x7C3AED),
                            title: "Dev A/B Switchboard & Feature Flags",
                            subtitle: "Toggle Dev flags and inspect live experiment metrics",
                            palette: p
                        ) {
                            store.isABLabOpen = true
                        }
                        Divider().overlay(p.border)
                    }
                    #endif

                    compactActionRow(
                        icon: "checkmark.shield.fill",
                        iconColor: p.sageInk,
                        title: "Privacy, Security & Legal",
                        subtitle: "GDPR export/deletion, disclaimers • \(AppVersion.displayLabel)",
                        palette: p
                    ) {
                        showLegalSheet = true
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(p.surface)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: p.shadowColor, radius: 8, x: 0, y: 3)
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

    @ViewBuilder
    private func solarPowerBanner(status st: FeederStatus, palette p: SanctuaryPalette) -> some View {
        let isValid = st.hasValidBattery
        let pct = max(0, min(100, st.batteryPct))
        let accentColor: Color = {
            if !isValid { return Color(hex: 0x38BDF8) }
            if st.solarCharging { return Color(hex: 0xF59E0B) }
            if pct <= 20 { return Color(hex: 0xEF4444) }
            return Color(hex: 0x22C55E)
        }()

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(isValid ? (st.solarCharging ? "☀️" : "🔋") : "🔌")
                    .font(.system(size: 22))
                VStack(alignment: .leading, spacing: 2) {
                    Text(isValid
                         ? (st.solarCharging ? "Solar Charging • \(pct)%" : "Battery Power • \(pct)%")
                         : "USB / Bench Power")
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(p.ink)
                    Text(isValid
                         ? "Pack voltage \(st.voltageString) • \(st.solarCharging ? "Panel actively topping up battery" : "Running on 18650 pack (solar standby)")"
                         : (st.rawD3Mv > 0
                            ? "No 18650 divider voltage (D3 reading \(st.rawD3VoltageString) — expect 1.65–2.10 V at 100kΩ/100kΩ midpoint)"
                            : "Waiting for battery voltage telemetry from feeder"))
                        .font(.system(size: 11.5))
                        .foregroundColor(p.inkSoft)
                }
                Spacer()
            }

            if isValid {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(p.bg)
                        Capsule()
                            .fill(accentColor)
                            .frame(width: max(8, geo.size.width * CGFloat(pct) / 100.0))
                            .animation(.easeOut(duration: 0.35), value: pct)
                    }
                }
                .frame(height: 8)
            }
        }
        .padding(12)
        .background(isValid ? (st.solarCharging ? p.warnBg : p.sageBg) : p.surfaceAlt)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(accentColor.opacity(0.35), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func compactActionRow(
        icon: String,
        iconColor: Color,
        title: String,
        subtitle: String,
        palette p: SanctuaryPalette,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(iconColor)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(p.ink)
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundColor(p.inkSoft)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(p.inkSoft.opacity(0.7))
            }
            .padding(.vertical, 11)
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
                    Text("Allows official AvianLens HTTPS Cloud (\(AppEnvironment.defaultCloudURL)) or private local-network URLs (.local, 192.168.x.x, 10.x.x.x). Arbitrary public hosts are blocked automatically.")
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
