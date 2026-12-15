import SwiftUI
import WatchKit

@main
struct AvianLensWatchApp: App {
    @StateObject private var manager = WatchSessionManager.shared

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environmentObject(manager)
                .onOpenURL { url in
                    if url.host == "listen" || url.absoluteString.contains("listen") {
                        manager.startRecording()
                    }
                }
        }
    }
}

struct WatchRootView: View {
    @EnvironmentObject var manager: WatchSessionManager
    @State private var selectedPage: Int = 0

    var body: some View {
        let tokens = BiomeThemeRegistry.resolvedTokens(
            biome: manager.snapshot.biome,
            season: manager.snapshot.season,
            isNight: true // OLED-optimized rich dark palette tinted by active NC/MN/Biome theme
        )

        TabView(selection: $selectedPage) {
            WatchScannerPage(tokens: tokens)
                .tag(0)
            WatchSightingsPage(tokens: tokens)
                .tag(1)
            WatchStyleAndBiomePage(tokens: tokens)
                .tag(2)
        }
        .tabViewStyle(.verticalPage)
        .background(Color(sharedHex: tokens.brandDeep).ignoresSafeArea())
    }
}

// MARK: - Page 1: Upgradeable Multi-Style Wrist Bird Song Catcher

struct WatchScannerPage: View {
    @EnvironmentObject var manager: WatchSessionManager
    let tokens: ThemeColorTokens

    var body: some View {
        let style = manager.snapshot.watchStyle
        let accent = Color(sharedHex: tokens.accent)
        let amber = Color(sharedHex: tokens.amber)

        VStack(spacing: 6) {
            // Active Biome + Season Header Pill
            HStack(spacing: 4) {
                Text(manager.snapshot.biome.emoji)
                Text(manager.snapshot.biome.shortTitle)
                    .font(.system(size: 10.5, weight: .bold))
                    .lineLimit(1)
                Text("·")
                Text(manager.snapshot.season.emoji)
            }
            .foregroundColor(Color(sharedHex: tokens.sageInk))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color(sharedHex: tokens.surfaceAlt).opacity(0.9))
            .clipShape(Capsule())

            // Style-Adaptive Acoustic Visualizer & Primary Trigger
            switch style {
            case .fieldCompass:
                fieldCompassBody(accent: accent, amber: amber)
            case .trailInstrument:
                trailInstrumentBody(accent: accent, amber: amber)
            case .sanctuary:
                sanctuaryBody(accent: accent, amber: amber)
            }

            if let msg = manager.statusBanner {
                Text(msg)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(amber)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, 6)
    }

    private func fieldCompassBody(accent: Color, amber: Color) -> some View {
        VStack(spacing: 7) {
            Button {
                manager.toggleRecording()
            } label: {
                ZStack {
                    Circle()
                        .stroke(accent.opacity(0.28), lineWidth: 5)
                        .frame(width: 96, height: 96)
                    Circle()
                        .trim(from: 0, to: manager.isRecording ? min(1.0, max(0.12, (manager.peakDb + 54.0) / 48.0)) : 0.72)
                        .stroke(
                            LinearGradient(colors: [accent, amber], startPoint: .topLeading, endPoint: .bottomTrailing),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: 96, height: 96)
                        .animation(.easeOut(duration: 0.1), value: manager.peakDb)

                    VStack(spacing: 2) {
                        Image(systemName: manager.isRecording ? "stop.fill" : "waveform.badge.mic")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(.white)
                        Text(manager.isRecording ? String(format: "%.1fs", manager.elapsedSeconds) : "CATCH")
                            .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                    }
                    .frame(width: 78, height: 78)
                    .background(manager.isRecording ? Color(sharedHex: 0xC9341E) : accent)
                    .clipShape(Circle())
                }
            }
            .buttonStyle(.plain)

            Text("\(manager.snapshot.speciesCount) species · Swipe ↑ for list")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(Color(sharedHex: tokens.inkSoft))
        }
    }

    private func trailInstrumentBody(accent: Color, amber: Color) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text("dB \(Int(manager.peakDb))")
                Spacer()
                Text(String(format: "%.1fs", manager.elapsedSeconds))
            }
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundColor(amber)

            HStack(alignment: .bottom, spacing: 2.5) {
                ForEach(0..<manager.levelBars.count, id: \.self) { i in
                    Capsule()
                        .fill(manager.isRecording ? accent : Color(sharedHex: tokens.sageInk).opacity(0.6))
                        .frame(width: 6, height: max(5, CGFloat(manager.levelBars[i]) * 38))
                }
            }
            .frame(height: 40, alignment: .bottom)

            Button {
                manager.toggleRecording()
            } label: {
                Label(manager.isRecording ? "STOP & SYNC" : "SCAN AUDIO", systemImage: manager.isRecording ? "stop.fill" : "mic.fill")
                    .font(.system(size: 12, weight: .heavy, design: .monospaced))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(manager.isRecording ? Color(sharedHex: 0xC9341E) : accent)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
        }
        .padding(8)
        .background(Color.black.opacity(0.45))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(accent.opacity(0.4), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func sanctuaryBody(accent: Color, amber: Color) -> some View {
        VStack(spacing: 8) {
            Text("AvianLens S3")
                .font(.system(size: 16, weight: .bold, design: .serif))
                .foregroundColor(.white)

            HStack(alignment: .bottom, spacing: 3) {
                ForEach(0..<10, id: \.self) { i in
                    let h = manager.isRecording ? CGFloat(manager.levelBars[min(i, manager.levelBars.count - 1)]) * 30 : 8
                    Capsule()
                        .fill(LinearGradient(colors: [accent, amber], startPoint: .bottom, endPoint: .top))
                        .frame(width: 6, height: max(6, h))
                }
            }
            .frame(height: 32, alignment: .bottom)

            Button {
                manager.toggleRecording()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: manager.isRecording ? "stop.circle.fill" : "waveform.badge.mic")
                    Text(manager.isRecording ? "Stop (\(String(format: "%.0fs", manager.elapsedSeconds)))" : "Catch Song")
                }
                .font(.system(size: 13, weight: .bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(manager.isRecording ? Color(sharedHex: 0xC9341E) : accent)
                .foregroundColor(.white)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Page 2: Digital Crown Recent Sightings & Life List Glance

struct WatchSightingsPage: View {
    @EnvironmentObject var manager: WatchSessionManager
    let tokens: ThemeColorTokens

    var body: some View {
        let accent = Color(sharedHex: tokens.accent)
        let activeNow = BirdScheduleEngine.schedules(for: manager.snapshot.biome, season: manager.snapshot.season).prefix(2)

        ScrollView {
            VStack(alignment: .leading, spacing: 7) {
                // Active Right Now in Current Biome (Quick Wrist Listening Glance!)
                VStack(alignment: .leading, spacing: 4) {
                    Text("ACTIVE NOW · \(manager.snapshot.biome.shortTitle.uppercased())")
                        .font(.system(size: 9, weight: .black))
                        .foregroundColor(Color(sharedHex: tokens.amber))
                    ForEach(activeNow) { bird in
                        let phase = bird.currentPhase()
                        HStack(spacing: 5) {
                            Text(phase.emoji).font(.system(size: 10))
                            Text(bird.species)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Spacer()
                            Text(bird.wakeWindow.formattedThreePercentTime)
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundColor(Color(sharedHex: tokens.sageInk))
                        }
                    }
                }
                .padding(7)
                .background(Color(sharedHex: tokens.surfaceAlt))
                .clipShape(RoundedRectangle(cornerRadius: 10))

                HStack {
                    Text("Life List")
                        .font(.system(size: 14, weight: .bold, design: .serif))
                        .foregroundColor(.white)
                    Spacer()
                    Text("\(manager.snapshot.speciesCount) sp")
                        .font(.system(size: 11, weight: .heavy))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(accent.opacity(0.28))
                        .foregroundColor(accent)
                        .clipShape(Capsule())
                }

                ForEach(manager.snapshot.recentSightings) { item in
                    HStack(spacing: 7) {
                        Image(systemName: item.isAudio ? "waveform" : "bird.fill")
                            .font(.system(size: 12))
                            .foregroundColor(Color(sharedHex: tokens.sageInk))

                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.species)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text("\(item.confidencePct)% · \(item.isAudio ? "Song" : "Feeder")")
                                .font(.system(size: 10))
                                .foregroundColor(Color(sharedHex: tokens.inkSoft))
                        }

                        Spacer()

                        Button {
                            manager.toggleFavorite(sightingId: item.id)
                        } label: {
                            Image(systemName: item.favorite ? "heart.fill" : "heart")
                                .font(.system(size: 12))
                                .foregroundColor(item.favorite ? accent : Color(sharedHex: tokens.inkSoft))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(7)
                    .background(Color(sharedHex: tokens.surface))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            .padding(.horizontal, 6)
        }
    }
}

// MARK: - Page 3: Upgradeable Watch Style & Biome Telemetry

struct WatchStyleAndBiomePage: View {
    @EnvironmentObject var manager: WatchSessionManager
    let tokens: ThemeColorTokens

    var body: some View {
        let accent = Color(sharedHex: tokens.accent)

        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Watch Style")
                    .font(.system(size: 13.5, weight: .bold, design: .serif))
                    .foregroundColor(.white)

                ForEach(WatchStylePack.allCases) { pack in
                    let active = manager.snapshot.watchStyle == pack
                    Button {
                        manager.setStyle(pack)
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: pack.icon)
                                .foregroundColor(active ? .white : accent)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(pack.title)
                                    .font(.system(size: 12, weight: .bold))
                                Text(pack.subtitle)
                                    .font(.system(size: 9.5))
                                    .opacity(0.8)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if active {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 12))
                            }
                        }
                        .padding(7)
                        .background(active ? accent : Color(sharedHex: tokens.surface))
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    manager.triggerPhoneScannerRemotely()
                } label: {
                    Label("Start iPhone Mic", systemImage: "iphone.radiowaves.left.and.right")
                        .font(.system(size: 11.5, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(Color(sharedHex: tokens.sageBg))
                        .foregroundColor(Color(sharedHex: tokens.sageInk))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 6)
        }
    }
}
