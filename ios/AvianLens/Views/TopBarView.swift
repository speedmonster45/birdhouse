import SwiftUI

struct TopBarView: View {
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var networkGuard: LocalNetworkGuard
    @EnvironmentObject var flags: FeatureFlagStore
    @EnvironmentObject var auth: AuthManager
    @EnvironmentObject var store: AvianLensStore

    var body: some View {
        let p = theme.palette
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                // Iconic Bird Brand Mark — tapping slides open the Interactive 3D Birdhouse & Bird Model!
                Button {
                    guard flags.showcase3DModel else { return }
                    store.closeTourOnly()
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
                        store.is3DShowcaseOpen = true
                    }
                } label: {
                    Text("🐦")
                        .font(.system(size: 19))
                        .frame(width: 38, height: 38)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: 0xE86445), Color(hex: 0xE89B2D)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .shadow(color: Color(hex: 0xE86445).opacity(0.4), radius: 7, x: 0, y: 3)
                }
                .accessibilityLabel("Open 3D Birdhouse & Bird Model")

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(AppEnvironment.displayName)
                            .font(SanctuaryFont.serif(18, weight: .bold))
                            .foregroundColor(Color(hex: 0xF7F5F0))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        if AppEnvironment.isDevApp {
                            Text("DEV")
                                .font(.system(size: 9, weight: .black))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color(hex: 0x7C3AED))
                                .clipShape(Capsule())
                        }
                    }

                    HStack(spacing: 5) {
                        Circle()
                            .fill(statusDotColor)
                            .frame(width: 7, height: 7)
                        Text(store.headerSubtitle)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(Color(hex: 0xB8CEC8))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 2)

                HStack(spacing: 6) {
                    #if DEV_APP
                    // 1-Tap Dedicated A/B Testing & Feature Flags Switchboard (AvianLensDev scheme ONLY!)
                    if flags.isDevOrBetaBuild && flags.devABSwitchboard {
                        Button {
                            store.isABLabOpen = true
                        } label: {
                            Text("🧪")
                                .font(.system(size: 14))
                                .frame(width: 34, height: 34)
                                .background(Color(hex: 0x7C3AED).opacity(0.85))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .accessibilityLabel("Open A/B Testing & Feature Flags Switchboard")
                    }
                    #endif

                    // Camera Menu: Hone In on Live Feeder Feed OR Snap with iPhone Camera (v1.6.0)
                    Menu {
                        let preferred = networkGuard.preferredLiveFeed
                        Button {
                            store.openLiveFeed(host: preferred?.cameraHost.isEmpty == false ? preferred?.cameraHost : nil)
                        } label: {
                            if let pref = preferred {
                                Label(
                                    "Hone In: \(pref.isFavorite ? "★ " : "")\(pref.displayName)",
                                    systemImage: "video.fill"
                                )
                            } else {
                                Label("Hone In on Live Feeder Feed", systemImage: "video.fill")
                            }
                        }

                        if networkGuard.pairedFeeders.count > 1 {
                            Section("Switch Feeder Camera") {
                                ForEach(networkGuard.pairedFeeders) { feeder in
                                    Button {
                                        let host = networkGuard.localCameraHost(for: feeder)
                                        store.openLiveFeed(host: host)
                                    } label: {
                                        Label(
                                            "\(feeder.isFavorite ? "★ " : "")\(feeder.displayName)",
                                            systemImage: feeder.isFavorite ? "star.fill" : "video"
                                        )
                                    }
                                }
                            }
                        }

                        if flags.phoneCameraCapture {
                            Divider()
                            Button {
                                store.isPhoneCameraOpen = true
                            } label: {
                                Label("Snap Bird with iPhone Camera", systemImage: "camera.fill")
                            }
                        }
                    } label: {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 13.5, weight: .bold))
                            .frame(width: 34, height: 34)
                            .background(p.accent)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .accessibilityLabel("Live Feeder Camera and iPhone Camera Options")
                    .tourTarget(.captureAction)

                    // Account / Google SSO Button
                    if flags.googleSSOAuth {
                        Button {
                            store.isAccountSheetOpen = true
                        } label: {
                            if let user = auth.currentUser {
                                Text(String(user.displayName.prefix(1)).uppercased())
                                    .font(.system(size: 13, weight: .heavy))
                                    .foregroundColor(.white)
                                    .frame(width: 34, height: 34)
                                    .background(Color(hex: 0x25A168))
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            } else {
                                Image(systemName: "person.crop.circle")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(width: 34, height: 34)
                                    .background(Color.white.opacity(0.13))
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                        }
                        .accessibilityLabel("Account & Google Sign In")
                    }

                    // Day / Night Cycle Toggle
                    Button {
                        theme.toggleManualTheme()
                        Task { await store.pushPreferencesPatch(["theme_mode": theme.schedule.rawValue]) }
                    } label: {
                        Text(theme.isNightActive ? "☀️" : "🌙")
                            .font(.system(size: 14))
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.13))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .accessibilityLabel("Switch Day and Night Cycle")

                    // Refresh Button
                    Button {
                        Task { await store.refreshAll() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(.white)
                            .rotationEffect(.degrees(store.isRefreshing ? 360 : 0))
                            .animation(store.isRefreshing ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .default, value: store.isRefreshing)
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.13))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .accessibilityLabel("Refresh Sanctuary")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(
                LinearGradient(
                    colors: [p.brandDeep, p.brand],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea(edges: .top)
            )

            // Seasonal & Location Biome Banner
            if flags.devBiomeThemes {
                let isRibbonB = flags.variant(for: "biome_theme_badge") == "B"
                let previewBiomes: [SanctuaryBiome] = [
                    .auto, .ncBlueRidge, .mnNorthwoods, .ncCoastOcean, .mnNorthShore, .swampWetlands, .azDesert, .nationalPark
                ]
                Button {
                    let curIdx = previewBiomes.firstIndex(of: theme.selectedBiome) ?? 0
                    let nextBiome = previewBiomes[(curIdx + 1) % previewBiomes.count]
                    theme.selectedBiome = nextBiome
                    flags.trackEvent(experiment: "biome_theme_badge", eventName: isRibbonB ? "ribbon_cycle_biome" : "pill_cycle_biome")
                } label: {
                    if isRibbonB {
                        HStack(spacing: 8) {
                            Image(systemName: theme.effectiveBiome.symbolName)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(p.accent)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(theme.activeBiomeBannerText)
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(p.ink)
                                    .lineLimit(1)
                                Text(theme.effectiveBiome.regionSubtitle)
                                    .font(.system(size: 10))
                                    .foregroundColor(p.inkSoft)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text("Tap Biome ↻")
                                .font(.system(size: 10, weight: .heavy))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(p.accent.opacity(0.15))
                                .foregroundColor(p.accent)
                                .clipShape(Capsule())
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(p.surfaceAlt)
                        .overlay(Rectangle().fill(p.border).frame(height: 1), alignment: .bottom)
                    } else {
                        HStack(spacing: 6) {
                            Text(theme.activeBiomeBannerText)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(p.sageInk)
                            Spacer()
                            Text("Switch Biome ↻")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(p.inkSoft)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .background(p.sageBg)
                        .overlay(Rectangle().fill(p.border).frame(height: 1), alignment: .bottom)
                    }
                }
            }

            // Sample Showcase Strip (matches web app demo-strip!)
            if store.showcaseActive {
                HStack(spacing: 8) {
                    Text("✨ Sample Showcase Active")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(p.warnInk)
                        .lineLimit(1)

                    Spacer()

                    Button("Guided Tour") {
                        store.openTour(step: 0)
                    }
                    .font(.system(size: 11.5, weight: .bold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(p.warnInk)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 7))

                    Button("Hide") {
                        store.setShowcaseEnabled(false)
                    }
                    .font(.system(size: 11.5, weight: .bold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(p.warnInk.opacity(0.16))
                    .foregroundColor(p.warnInk)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(p.warnBg)
                .overlay(Rectangle().fill(p.border).frame(height: 1), alignment: .bottom)
            }
        }
    }

    private var statusDotColor: Color {
        if store.hubConnected && store.feederStatus.online {
            return Color(hex: 0x4ADE80)
        } else if networkGuard.isOnWiFi {
            return Color(hex: 0xF59E0B)
        } else {
            return Color(hex: 0x38BDF8)
        }
    }
}
