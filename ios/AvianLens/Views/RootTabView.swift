import SwiftUI

struct BackdropScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct ParallaxScrollTracker: View {
    var body: some View {
        GeometryReader { geo in
            Color.clear
                .preference(
                    key: BackdropScrollOffsetKey.self,
                    value: geo.frame(in: .named("SanctuaryScrollSpace")).minY
                )
        }
        .frame(height: 0)
    }
}

struct RootTabView: View {
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var store: AvianLensStore
    @State private var scrollParallaxY: CGFloat = 0

    var body: some View {
        let p = theme.palette

        ZStack {
            // Main App Shell (slides smoothly left when 3D Birdhouse & Bird Model opens!)
            VStack(spacing: 0) {
                TopBarView()

                ZStack {
                    BiomeParallaxBackdropView(scrollOffsetY: scrollParallaxY)

                    switch store.selectedTab {
                    case .feed:
                        FeedView()
                    case .listen:
                        BirdSongCatcherView()
                    case .lifelist:
                        LifeListView()
                    case .settings:
                        FeederSettingsView()
                    }
                }
                .coordinateSpace(name: "SanctuaryScrollSpace")
                .onPreferenceChange(BackdropScrollOffsetKey.self) { val in
                    scrollParallaxY = val
                }
                .onChange(of: store.selectedTab) { _, _ in
                    scrollParallaxY = 0
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Custom Sanctuary Bottom Navigation Bar (matches styles.css .bottom-nav!)
                HStack(spacing: 6) {
                    ForEach(AppTab.allCases) { tab in
                        let isActive = store.selectedTab == tab
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                store.selectedTab = tab
                            }
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 18, weight: isActive ? .bold : .medium))
                                Text(tab.title)
                                    .font(.system(size: 11, weight: .bold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .foregroundColor(isActive ? p.accent : p.inkSoft)
                            .background(isActive ? p.accent.opacity(0.12) : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .padding(.bottom, 6)
                .background(p.surface.ignoresSafeArea(edges: .bottom))
                .overlay(Rectangle().fill(p.border).frame(height: 1), alignment: .top)
            }
            .offset(x: store.is3DShowcaseOpen ? -UIScreen.main.bounds.width : 0)
            .opacity(store.is3DShowcaseOpen ? 0.25 : 1)
            .allowsHitTesting(!store.is3DShowcaseOpen)

            // Hidden Interactive 3D Birdhouse & Perched Bird Model Showcase
            if store.is3DShowcaseOpen {
                Feeder3DShowcaseView()
                    .transition(.move(edge: .trailing))
                    .zIndex(50)
            }

            // Toast Notification Pill
            if let toast = store.toastMessage {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(p.brandDeep.opacity(0.95))
                        .overlay(Capsule().stroke(p.accent.opacity(0.6), lineWidth: 1))
                        .clipShape(Capsule())
                        .shadow(color: Color.black.opacity(0.28), radius: 12, x: 0, y: 6)
                        .padding(.bottom, 76)
                        .padding(.horizontal, 20)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(70)
            }
        }
        .overlayPreferenceValue(TourTargetPreferenceKey.self) { anchors in
            if store.tourOpen && !store.is3DShowcaseOpen {
                SpotlightTourOverlay(anchors: anchors)
                    .transition(.opacity)
                    .zIndex(90)
            }
        }
        .sheet(isPresented: $store.isWiFiSetupOpen) {
            WiFiSetupSheet()
        }
        .sheet(isPresented: $store.isLiveFeedOpen) {
            LiveFeederPreviewSheet()
        }
        .sheet(isPresented: $store.isPhoneCameraOpen) {
            PhoneCameraCaptureView()
        }
        .sheet(isPresented: $store.isAccountSheetOpen) {
            AccountSheet()
        }
        .sheet(isPresented: $store.isABLabOpen) {
            DevABLabView()
        }
        .alert(store.alertTitle ?? "AvianLens S3", isPresented: Binding(
            get: { store.alertMessage != nil },
            set: { if !$0 { store.alertMessage = nil; store.alertTitle = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.alertMessage ?? "")
        }
    }
}
