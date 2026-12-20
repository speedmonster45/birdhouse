import SwiftUI

/// Regional "Birds Active Right Now" schedule card + full Schedule & 3% Wake/Sleep Alert Sheet.
/// Shows what birds should be in your active Biome & Season given the current time of day,
/// with optional per-species notifications triggered 3% of the way into Wake & Sleep windows!
struct BirdScheduleCardView: View {
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var flags: FeatureFlagStore
    @EnvironmentObject var store: AvianLensStore
    @ObservedObject var scheduleAlerts = BirdScheduleNotificationManager.shared

    @State private var showFullSheet = false

    var body: some View {
        let p = theme.palette
        let birds = BirdScheduleEngine.schedules(for: theme.effectiveBiome, season: theme.effectiveSeason)
        let activeCount = birds.filter { $0.isActiveNow() }.count
        let variant = flags.variant(for: "schedule_card_style")

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("🗓️ Local Bird Schedule")
                            .font(SanctuaryFont.serif(16.5, weight: .bold))
                            .foregroundColor(p.ink)
                        if flags.isDevOrBetaBuild {
                            Text("VAR \(variant)")
                                .font(.system(size: 9, weight: .black))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(p.accent.opacity(0.14))
                                .foregroundColor(p.accent)
                                .clipShape(Capsule())
                        }
                    }
                    Text("\(theme.effectiveBiome.emoji) \(theme.effectiveBiome.shortTitle) · \(activeCount) active right now")
                        .font(.system(size: 11.5))
                        .foregroundColor(p.inkSoft)
                }
                Spacer()
                Button {
                    flags.trackEvent(experiment: "schedule_card_style", eventName: "open_full_schedule")
                    showFullSheet = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: scheduleAlerts.totalScheduledCount > 0 ? "bell.badge.fill" : "bell")
                        Text(scheduleAlerts.totalScheduledCount > 0 ? "\(scheduleAlerts.totalScheduledCount) Alerts" : "3% Alerts")
                    }
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(p.sageBg)
                    .foregroundColor(p.sageInk)
                    .clipShape(Capsule())
                }
            }

            if variant == "A" {
                // Variant A: Compact Horizontal Active-Now Carousel
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 9) {
                        ForEach(birds.prefix(5)) { bird in
                            let phase = bird.currentPhase()
                            Button {
                                flags.trackEvent(experiment: "schedule_card_style", eventName: "carousel_bird_tap")
                                showFullSheet = true
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(Color(hex: bird.accentHex))
                                            .frame(width: 8, height: 8)
                                        Text(phase.emoji)
                                            .font(.system(size: 11))
                                        Spacer()
                                        if scheduleAlerts.isWakeEnabled(for: bird) || scheduleAlerts.isSleepEnabled(for: bird) {
                                            Image(systemName: "bell.fill")
                                                .font(.system(size: 10))
                                                .foregroundColor(p.accent)
                                        }
                                    }
                                    Text(bird.species)
                                        .font(.system(size: 12.5, weight: .bold))
                                        .foregroundColor(p.ink)
                                        .lineLimit(1)
                                    Text(phase.rawValue)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(bird.isActiveNow() ? p.sageInk : p.inkSoft)
                                    Text("🌅 \(bird.wakeWindow.formattedThreePercentTime) · 🌙 \(bird.sleepWindow.formattedThreePercentTime)")
                                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                        .foregroundColor(p.inkSoft)
                                        .lineLimit(1)
                                }
                                .frame(width: 158, alignment: .leading)
                                .padding(10)
                                .background(p.surfaceAlt)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(bird.isActiveNow() ? p.accent.opacity(0.45) : p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                }
            } else {
                // Variant B: Inline Wake/Sleep Timeline Rows with 1-Tap 3% Alert Toggles
                VStack(spacing: 8) {
                    ForEach(birds.prefix(3)) { bird in
                        scheduleInlineRow(bird, palette: p)
                    }
                }
            }
        }
        .padding(14)
        .background(p.surface)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: p.shadowColor, radius: 8, x: 0, y: 3)
        .sheet(isPresented: $showFullSheet) {
            BirdScheduleFullSheet()
        }
    }

    private func scheduleInlineRow(_ bird: BirdScheduleProfile, palette p: SanctuaryPalette) -> some View {
        let phase = bird.currentPhase()
        let wakeOn = scheduleAlerts.isWakeEnabled(for: bird)
        let sleepOn = scheduleAlerts.isSleepEnabled(for: bird)

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Circle().fill(Color(hex: bird.accentHex)).frame(width: 8, height: 8)
                Text(bird.species)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(p.ink)
                Spacer()
                Text("\(phase.emoji) \(phase.rawValue)")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(bird.isActiveNow() ? p.sageInk : p.inkSoft)
            }

            Text(bird.peakListeningTip)
                .font(.system(size: 11.5))
                .foregroundColor(p.inkSoft)
                .lineLimit(2)

            HStack(spacing: 6) {
                Button {
                    Task {
                        await scheduleAlerts.toggleWakeAlert(for: bird)
                        flags.trackEvent(experiment: "schedule_card_style", eventName: "toggle_wake_3pct")
                        if let note = scheduleAlerts.statusNote { store.showToast(note) }
                    }
                } label: {
                    Text("🌅 Wake 3% · \(bird.wakeWindow.formattedThreePercentTime)")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(wakeOn ? p.accent : p.bg)
                        .foregroundColor(wakeOn ? .white : p.ink)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(wakeOn ? p.accent : p.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                Button {
                    Task {
                        await scheduleAlerts.toggleSleepAlert(for: bird)
                        flags.trackEvent(experiment: "schedule_card_style", eventName: "toggle_sleep_3pct")
                        if let note = scheduleAlerts.statusNote { store.showToast(note) }
                    }
                } label: {
                    Text("🌙 Roost 3% · \(bird.sleepWindow.formattedThreePercentTime)")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(sleepOn ? p.brand : p.bg)
                        .foregroundColor(sleepOn ? .white : p.ink)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(sleepOn ? p.brand : p.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                Spacer()
            }
        }
        .padding(10)
        .background(p.surfaceAlt)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct BirdScheduleFullSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var store: AvianLensStore
    @ObservedObject var scheduleAlerts = BirdScheduleNotificationManager.shared

    var body: some View {
        let p = theme.palette
        let birds = BirdScheduleEngine.schedules(for: theme.effectiveBiome, season: theme.effectiveSeason)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(theme.effectiveBiome.emoji) \(theme.effectiveBiome.displayName)")
                            .font(SanctuaryFont.serif(18, weight: .bold))
                            .foregroundColor(p.ink)
                        Text("Optional daily alerts fire at exactly 3% into a bird's Wake or Sleep/Roost window (and mirror to your Apple Watch) so you catch peak songs & feeder arrivals.")
                            .font(.system(size: 12.5))
                            .foregroundColor(p.inkSoft)
                    }
                    .padding(13)
                    .background(p.surface)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    ForEach(birds) { bird in
                        let phase = bird.currentPhase()
                        let wakeOn = scheduleAlerts.isWakeEnabled(for: bird)
                        let sleepOn = scheduleAlerts.isSleepEnabled(for: bird)

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Circle().fill(Color(hex: bird.accentHex)).frame(width: 10, height: 10)
                                Text(bird.species)
                                    .font(SanctuaryFont.serif(16.5, weight: .bold))
                                    .foregroundColor(p.ink)
                                Spacer()
                                Text("\(phase.emoji) \(phase.rawValue)")
                                    .font(.system(size: 11, weight: .bold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(bird.isActiveNow() ? p.sageBg : p.surfaceAlt)
                                    .foregroundColor(bird.isActiveNow() ? p.sageInk : p.inkSoft)
                                    .clipShape(Capsule())
                            }

                            Text(bird.peakListeningTip)
                                .font(.system(size: 12.5))
                                .foregroundColor(p.ink)
                            Text("📍 Look near: \(bird.bestSightingSpot)")
                                .font(.system(size: 11.5))
                                .foregroundColor(p.inkSoft)

                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text("🌅 Wake Window: \(bird.wakeWindow.formattedRange)")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundColor(p.ink)
                                    Spacer()
                                    Text("3% @ \(bird.wakeWindow.formattedThreePercentTime)")
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundColor(p.accent)
                                }
                                HStack {
                                    Text("🌙 Sleep/Roost: \(bird.sleepWindow.formattedRange)")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundColor(p.ink)
                                    Spacer()
                                    Text("3% @ \(bird.sleepWindow.formattedThreePercentTime)")
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundColor(p.brand)
                                }
                            }
                            .padding(9)
                            .background(p.surfaceAlt)
                            .clipShape(RoundedRectangle(cornerRadius: 10))

                            HStack(spacing: 8) {
                                Button {
                                    Task {
                                        await scheduleAlerts.toggleWakeAlert(for: bird)
                                        if let note = scheduleAlerts.statusNote { store.showToast(note) }
                                    }
                                } label: {
                                    Label(wakeOn ? "Wake 3% ON" : "Notify Wake (3%)", systemImage: wakeOn ? "bell.fill" : "bell")
                                        .font(.system(size: 11.5, weight: .bold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(wakeOn ? p.accent : p.bg)
                                        .foregroundColor(wakeOn ? .white : p.ink)
                                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(wakeOn ? p.accent : p.border, lineWidth: 1))
                                        .clipShape(RoundedRectangle(cornerRadius: 9))
                                }

                                Button {
                                    Task {
                                        await scheduleAlerts.toggleSleepAlert(for: bird)
                                        if let note = scheduleAlerts.statusNote { store.showToast(note) }
                                    }
                                } label: {
                                    Label(sleepOn ? "Roost 3% ON" : "Notify Roost (3%)", systemImage: sleepOn ? "moon.stars.fill" : "moon")
                                        .font(.system(size: 11.5, weight: .bold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(sleepOn ? p.brand : p.bg)
                                        .foregroundColor(sleepOn ? .white : p.ink)
                                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(sleepOn ? p.brand : p.border, lineWidth: 1))
                                        .clipShape(RoundedRectangle(cornerRadius: 9))
                                }
                            }

                            Button {
                                Task {
                                    await scheduleAlerts.sendPreviewAlert(for: bird, isWake: true)
                                    if let note = scheduleAlerts.statusNote { store.showToast(note) }
                                }
                            } label: {
                                Text("Test 3% Alert on iPhone & Watch (5s)")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(p.accent)
                            }
                        }
                        .padding(14)
                        .background(p.surface)
                        .overlay(RoundedRectangle(cornerRadius: 15).stroke(p.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 15))
                    }
                }
                .padding(14)
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Bird Schedules & 3% Alerts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(p.accent)
                }
            }
        }
    }
}
