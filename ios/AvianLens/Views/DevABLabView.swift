import SwiftUI

/// Dedicated A/B Testing Switchboard, Feature Flags & Live Metrics View.
/// Accessible in 1 tap from the top bar `🧪` button on any screen (Dev & TestFlight Beta only;
/// strictly excluded in App Store Production builds).
struct DevABLabView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var flags: FeatureFlagStore
    @EnvironmentObject var auth: AuthManager
    @EnvironmentObject var networkGuard: LocalNetworkGuard
    @EnvironmentObject var store: AvianLensStore

    enum LabSection: String, CaseIterable, Identifiable {
        case abTests = "A/B Switchboard"
        case featureFlags = "Feature Flags"
        case metrics = "Live Metrics"
        var id: String { rawValue }
    }

    @State private var activeSection: LabSection = .abTests
    @State private var abSummary: ExperimentsSummaryPayload?
    @State private var loadingSummary = false

    private let experimentDefs: [(key: String, title: String, descA: String, descB: String)] = [
        ("forecast_card_style", "Prime Birding Forecast", "Dawn/Dusk Banner", "6-Hr Strip + Seed ETA"),
        ("schedule_card_style", "Bird Schedule & 3% Alerts", "Active Carousel", "Inline 3% Alert Rows"),
        ("rarity_badge_style", "Species Rarity & XP", "Subtle Rarity Pill", "Gold XP + Points"),
        ("compare_layout", "Look-Alike Compare", "Quick Hint Guide", "Field-Mark Checklist"),
        ("biome_theme_badge", "Biome Theme Header", "Compact Pill", "Location Ribbon"),
        ("cad_default_view", "3D CAD Default View", "Printed Studio", "CAD Blueprint"),
        ("watch_default_style", "Watch Default Style", "Field Compass", "Trail Instrument"),
        ("confidence_display", "Confidence Badge", "Numeric % Pill", "Verified High Tier"),
        ("feed_layout", "Feed Layout", "Editorial Grid", "Wide Showcase")
    ]

    var body: some View {
        let p = theme.palette

        NavigationStack {
            VStack(spacing: 0) {
                Picker("Lab Section", selection: $activeSection) {
                    ForEach(LabSection.allCases) { sec in
                        Text(sec.rawValue).tag(sec)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(p.surface)
                .overlay(Rectangle().fill(p.border).frame(height: 1), alignment: .bottom)

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        switch activeSection {
                        case .abTests:
                            abSwitchboardSection(palette: p)
                        case .featureFlags:
                            featureFlagsSection(palette: p)
                        case .metrics:
                            metricsSection(palette: p)
                        }
                    }
                    .padding(14)
                }
                .background(p.bg.ignoresSafeArea())
            }
            .navigationTitle(flags.isTestFlightBuild && !flags.isDebugAppBuild ? "🧪 Beta A/B Switchboard" : "🧪 Dev A/B Switchboard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.bold)
                        .foregroundColor(p.accent)
                }
            }
            .onChange(of: activeSection) { _, next in
                if next == .metrics {
                    loadMetrics()
                }
            }
        }
    }

    // MARK: - Tab 1: A/B Experiment Switchboard

    private func abSwitchboardSection(palette p: SanctuaryPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Release \(AppVersion.displayLabel) · Flip any experiment between Variant A and Variant B live. Changes apply immediately across Feed, Sightings, 3D CAD, and Apple Watch.")
                .font(.system(size: 12))
                .foregroundColor(p.inkSoft)

            ForEach(experimentDefs, id: \.key) { exp in
                let current = flags.variant(for: exp.key)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(exp.title)
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(p.ink)
                        Text(current == "A" ? "A: \(exp.descA)" : "B: \(exp.descB)")
                            .font(.system(size: 11.5))
                            .foregroundColor(p.inkSoft)
                    }
                    Spacer()

                    HStack(spacing: 4) {
                        variantPill("A", active: current == "A", palette: p) {
                            if current != "A" { flags.flipDevVariant(exp.key) }
                        }
                        variantPill("B", active: current == "B", palette: p) {
                            if current != "B" { flags.flipDevVariant(exp.key) }
                        }
                    }
                }
                .padding(12)
                .background(p.surface)
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(p.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 13))
            }
        }
    }

    private func variantPill(_ label: String, active: Bool, palette p: SanctuaryPalette, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .heavy))
                .frame(width: 34, height: 30)
                .background(active ? Color(hex: 0x7C3AED) : p.surfaceAlt)
                .foregroundColor(active ? .white : p.inkSoft)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(active ? Color(hex: 0x7C3AED) : p.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    // MARK: - Tab 2: Feature Flags

    private func featureFlagsSection(palette p: SanctuaryPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Experimental flags are strictly OFF in App Store Production and ON in Dev / TestFlight Beta.")
                .font(.system(size: 12))
                .foregroundColor(p.inkSoft)

            VStack(spacing: 8) {
                flagToggle("Regional Bird Schedules & 3% Alerts", key: "dev_bird_schedules", value: flags.devBirdSchedules, palette: p)
                flagToggle("Seasonal & NC/MN Biome Parallax", key: "dev_biome_themes", value: flags.devBiomeThemes, palette: p)
                flagToggle("Apple Watch Upgradeable Styles", key: "dev_watch_styles", value: flags.devWatchStyles, palette: p)
                flagToggle("Prime Birding Activity Forecast", key: "dev_activity_forecast", value: flags.devActivityForecast, palette: p)
                flagToggle("Species Rarity & Discovery XP", key: "dev_rarity_badges", value: flags.devRarityBadges, palette: p)
                flagToggle("Look-Alike Species Compare", key: "dev_species_compare", value: flags.devSpeciesCompare, palette: p)
                flagToggle("3D CAD Blueprint Mode", key: "dev_cad_blueprint", value: flags.devCadBlueprint, palette: p)
                if flags.isDebugAppBuild {
                    Divider().overlay(p.border)
                    flagToggle("USB-C Bench Snap (Xcode Debug Only)", key: "usb_snap_bench", value: flags.usbSnapBench, palette: p)
                }
            }
            .padding(14)
            .background(p.surface)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.border, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 14))

            if flags.isDebugAppBuild && flags.usbSnapBench {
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
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
                .padding(13)
                .background(p.surface)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.accent.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }

            Button {
                flags.clearDevOverrides()
                store.showToast("Reset all Dev/Beta flags & A/B variants to defaults")
            } label: {
                Text("Reset All Flags & Variants to Defaults")
                    .font(.system(size: 13, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(p.surfaceAlt)
                    .foregroundColor(p.ink)
                    .overlay(RoundedRectangle(cornerRadius: 11).stroke(p.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 11))
            }
        }
    }

    private func flagToggle(_ label: String, key: String, value: Bool, palette p: SanctuaryPalette) -> some View {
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

    // MARK: - Tab 3: Live A/B Metrics

    private func metricsSection(palette p: SanctuaryPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Visitor: \(flags.visitorId)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(p.ink)
                    Text("Server Env: \(abSummary?.env ?? flags.serverEnv) · Total Tracked: \(abSummary?.totalEvents ?? 0)")
                        .font(.system(size: 11.5))
                        .foregroundColor(p.inkSoft)
                }
                Spacer()
                Button("Refresh") { loadMetrics() }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(p.accent)
            }
            .padding(12)
            .background(p.surface)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(p.border, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 12))

            if loadingSummary {
                ProgressView("Fetching live metrics...")
                    .frame(maxWidth: .infinity)
                    .padding()
            } else {
                ForEach(experimentDefs, id: \.key) { exp in
                    let bucket = abSummary?.experiments?[exp.key]
                    let aServer = bucket?["A"]?.events ?? 0
                    let bServer = bucket?["B"]?.events ?? 0
                    let aLocal = flags.localEventCounts["\(exp.key):A"] ?? 0
                    let bLocal = flags.localEventCounts["\(exp.key):B"] ?? 0

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(exp.title)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(p.ink)
                            Spacer()
                            Text("Active: \(flags.variant(for: exp.key))")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundColor(Color(hex: 0x7C3AED))
                        }
                        Text("Variant A: \(aServer) server · \(aLocal) this session")
                            .font(.system(size: 11.5))
                            .foregroundColor(p.inkSoft)
                        Text("Variant B: \(bServer) server · \(bLocal) this session")
                            .font(.system(size: 11.5))
                            .foregroundColor(p.inkSoft)
                    }
                    .padding(11)
                    .background(p.surface)
                    .overlay(RoundedRectangle(cornerRadius: 11).stroke(p.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 11))
                }
            }
        }
    }

    private func loadMetrics() {
        loadingSummary = true
        Task {
            abSummary = await flags.fetchExperimentsSummary(baseURL: auth.accountServerURL)
            loadingSummary = false
        }
    }
}
