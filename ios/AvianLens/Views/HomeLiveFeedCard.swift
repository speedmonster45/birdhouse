import SwiftUI
import UIKit

/// Inline Live Feeder Camera card displayed directly on the Home Screen (`FeedView`, v1.6.0).
/// Automatically opens to the first favorited camera feed (if any), otherwise the first feed in the list.
/// Tapping the live video or the Hone In button opens the full-screen zoomable `LiveFeederPreviewSheet`.
/// Preserves App Store compliance: never triggers Local Network prompts on cold launch when no feeder is paired.
struct HomeLiveFeedCard: View {
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var networkGuard: LocalNetworkGuard
    @EnvironmentObject var store: AvianLensStore

    @State private var selectedDeviceId: String? = nil
    @State private var currentImage: UIImage?
    @State private var feederInfo: LocalFeederInfoResponse?
    @State private var isPaused: Bool = false
    @State private var isUploading: Bool = false
    @State private var lastLatencyMs: Int = 0
    @State private var statusHint: String = "Connecting to live backyard camera..."
    @State private var errorHint: String? = nil
    @State private var selectedCloudSighting: Sighting? = nil

    private let api = AvianLensAPI()

    private var latestCloudPhotoSighting: Sighting? {
        store.effectiveSightings.first(where: {
            $0.isBird && !$0.isSample && $0.mediaType == .photo && !$0.imagePath.isEmpty
        })
    }

    private var activeFeed: PreferredLiveCameraFeed? {
        if let manualDev = selectedDeviceId {
            if let paired = networkGuard.pairedFeeders.first(where: {
                $0.deviceId.caseInsensitiveCompare(manualDev) == .orderedSame
            }) {
                let host = networkGuard.localCameraHost(for: paired) ?? ""
                return PreferredLiveCameraFeed(
                    deviceId: paired.deviceId,
                    displayName: paired.displayName,
                    cameraHost: host,
                    isFavorite: paired.isFavorite,
                    pairedFeederId: paired.id,
                    isDiscoveredOnly: false
                )
            }
            if let disc = networkGuard.discoveredFeeders.first(where: {
                $0.deviceId.caseInsensitiveCompare(manualDev) == .orderedSame
            }) {
                return PreferredLiveCameraFeed(
                    deviceId: disc.deviceId,
                    displayName: disc.name,
                    cameraHost: disc.host,
                    isFavorite: false,
                    pairedFeederId: nil,
                    isDiscoveredOnly: true
                )
            }
        }
        return networkGuard.preferredLiveFeed
    }

    private var activeHost: String {
        activeFeed?.cameraHost ?? ""
    }

    private var shouldStream: Bool {
        activeFeed != nil &&
        networkGuard.isOnWiFi &&
        !activeHost.isEmpty &&
        !isPaused &&
        store.selectedTab == .feed &&
        !store.isLiveFeedOpen &&
        scenePhase == .active
    }

    private var streamTaskKey: String {
        "\(shouldStream)|\(networkGuard.isOnWiFi)|\(activeHost)|\(activeFeed?.deviceId ?? "")"
    }

    var body: some View {
        let p = theme.palette

        Group {
            if let feed = activeFeed {
                liveCardBody(feed: feed, palette: p)
            } else {
                unpairedDiscoveryBanner(palette: p)
            }
        }
        .task(id: streamTaskKey) {
            await runInlineStreamLoop()
        }
        .sheet(item: $selectedCloudSighting) { sighting in
            SightingDetailSheet(sighting: sighting)
        }
    }

    private func liveCardBody(feed: PreferredLiveCameraFeed, palette p: SanctuaryPalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            // Card Header
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(currentImage != nil && !isPaused ? Color(hex: 0xEF4444) : (activeHost.isEmpty ? p.amber : Color(hex: 0x4ADE80)))
                        .frame(width: 8, height: 8)
                    Text("LIVE BACKYARD FEED")
                        .font(.system(size: 10.5, weight: .black))
                        .foregroundColor(p.accent)
                }

                if feed.isFavorite {
                    Label("Favorite", systemImage: "star.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color(hex: 0xB45309))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Color(hex: 0xFBBF24).opacity(0.22))
                        .clipShape(Capsule())
                }

                Spacer()

                if let info = feederInfo {
                    Text("\(info.rssi) dBm")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundColor(p.inkSoft)
                }

                Button {
                    toggleFavorite(for: feed)
                } label: {
                    Image(systemName: feed.isFavorite ? "star.fill" : "star")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(feed.isFavorite ? Color(hex: 0xF59E0B) : p.inkSoft)
                        .frame(width: 28, height: 28)
                        .background(p.surfaceAlt)
                        .clipShape(Circle())
                }
                .accessibilityLabel(feed.isFavorite ? "Unfavorite Camera Feed" : "Favorite Camera Feed")
            }

            // Interactive Live Video Viewport (Wi-Fi Live Stream OR Cellular Latest Cloud Capture!)
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color(hex: 0x0E1B18))
                    .frame(height: 215)

                if let img = currentImage, networkGuard.isOnWiFi {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 215)
                        .frame(maxWidth: .infinity)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                } else if store.feederStatus.hasLatestFrame, !store.feederStatus.latestImageUrl.isEmpty {
                    SightingPhotoView(
                        imagePath: "\(store.feederStatus.latestImageUrl)?t=\(Int(store.feederStatus.lastSeen))",
                        hubURL: networkGuard.activeHubURL
                    )
                        .frame(height: 215)
                        .frame(maxWidth: .infinity)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                } else if !networkGuard.isOnWiFi, let latest = latestCloudPhotoSighting {
                    SightingPhotoView(imagePath: latest.imagePath, hubURL: networkGuard.activeHubURL)
                        .frame(height: 215)
                        .frame(maxWidth: .infinity)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: !networkGuard.isOnWiFi ? "icloud.fill" : (activeHost.isEmpty ? "wifi.exclamationmark" : "video.badge.waveform"))
                            .font(.system(size: 30))
                            .foregroundColor(Color(hex: 0x7BA399))
                        Text(!networkGuard.isOnWiFi
                             ? "\(feed.displayName) — Viewing from Cellular. Your cloud bird feed stays synced anywhere!"
                             : (activeHost.isEmpty ? "\(feed.displayName) — Tap Find on Wi-Fi to stream live" : (errorHint ?? statusHint)))
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(Color(hex: 0xC6D9D4))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 18)
                    }
                }

                // Top & Bottom HUD Overlays
                VStack {
                    HStack {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(!networkGuard.isOnWiFi ? Color(hex: 0x38BDF8) : (isPaused ? p.amber : (currentImage != nil ? Color(hex: 0xEF4444) : Color(hex: 0x4ADE80))))
                                .frame(width: 7, height: 7)
                            Text(liveOverlayBadgeText(feed: feed))
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.68))
                        .clipShape(Capsule())

                        Spacer()

                        if !networkGuard.isOnWiFi, let latest = latestCloudPhotoSighting {
                            Button {
                                selectedCloudSighting = latest
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "info.circle.fill")
                                        .font(.system(size: 10.5, weight: .bold))
                                    Text(latest.displaySpecies)
                                        .font(.system(size: 10.5, weight: .bold))
                                        .lineLimit(1)
                                }
                                .foregroundColor(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Color.black.opacity(0.68))
                                .clipShape(Capsule())
                            }
                        } else {
                            // Hone In (Expand to Zoomable Live Feed)
                            Button {
                                openHoneIn(for: feed)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                                        .font(.system(size: 10.5, weight: .bold))
                                    Text("Hone In")
                                        .font(.system(size: 10.5, weight: .bold))
                                }
                                .foregroundColor(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Color.black.opacity(0.68))
                                .clipShape(Capsule())
                            }
                            .accessibilityLabel("Hone In on \(feed.displayName)")
                        }
                    }
                    .padding(10)

                    Spacer()
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 14))
            .onTapGesture {
                if !networkGuard.isOnWiFi, let latest = latestCloudPhotoSighting {
                    selectedCloudSighting = latest
                } else {
                    openHoneIn(for: feed)
                }
            }

            // Multi-Camera Switcher Pills (if multiple paired or discovered cameras exist)
            let switcherItems = allCameraOptions()
            if switcherItems.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(switcherItems, id: \.deviceId) { item in
                            let isSelected = item.deviceId.caseInsensitiveCompare(feed.deviceId) == .orderedSame
                            Button {
                                selectedDeviceId = item.deviceId
                                currentImage = nil
                                errorHint = nil
                                isPaused = false
                            } label: {
                                HStack(spacing: 4) {
                                    if item.isFavorite {
                                        Image(systemName: "star.fill")
                                            .font(.system(size: 9.5))
                                            .foregroundColor(isSelected ? Color(hex: 0xFDE047) : Color(hex: 0xF59E0B))
                                    }
                                    Text(item.displayName)
                                        .font(.system(size: 11.5, weight: .bold))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(isSelected ? p.accent : p.surfaceAlt)
                                .foregroundColor(isSelected ? .white : p.ink)
                                .overlay(RoundedRectangle(cornerRadius: 9).stroke(isSelected ? p.accent : p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 9))
                            }
                        }
                    }
                }
            }

            // Action Controls Row
            HStack(spacing: 8) {
                if !networkGuard.isOnWiFi {
                    Button {
                        Task { await store.queueRemoteSnapshot() }
                    } label: {
                        Label("Queue Cloud Check-In", systemImage: "icloud.and.arrow.down")
                            .font(.system(size: 12, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8.5)
                            .background(networkGuard.canRemoteControlActiveFeeder ? p.accent : p.surfaceAlt)
                            .foregroundColor(networkGuard.canRemoteControlActiveFeeder ? .white : p.inkSoft)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .disabled(!networkGuard.canRemoteControlActiveFeeder)

                    Button {
                        Task { await store.refreshAll() }
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8.5)
                            .background(p.sageBg)
                            .foregroundColor(p.sageInk)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                } else if activeHost.isEmpty {
                    Button {
                        networkGuard.startLocalDiscovery()
                    } label: {
                        HStack(spacing: 5) {
                            if networkGuard.isScanningLAN {
                                ProgressView().scaleEffect(0.75)
                            } else {
                                Image(systemName: "dot.radiowaves.left.and.right")
                            }
                            Text(networkGuard.isScanningLAN ? "Finding..." : "Find on Wi-Fi")
                                .font(.system(size: 12, weight: .bold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8.5)
                        .background(p.accent)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .disabled(networkGuard.isScanningLAN)
                } else {
                    Button {
                        isPaused.toggle()
                    } label: {
                        Label(isPaused ? "Resume" : "Pause", systemImage: isPaused ? "play.fill" : "pause.fill")
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8.5)
                            .background(p.surfaceAlt)
                            .foregroundColor(p.ink)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    Button {
                        Task { await snapAndIdentify(host: activeHost) }
                    } label: {
                        HStack(spacing: 5) {
                            if isUploading {
                                ProgressView().tint(.white).scaleEffect(0.75)
                            } else {
                                Image(systemName: "sparkles")
                            }
                            Text(isUploading ? "IDing..." : "Snap & ID")
                                .font(.system(size: 12, weight: .bold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8.5)
                        .background(isUploading ? p.inkSoft.opacity(0.4) : p.accent)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .disabled(isUploading)
                }

                if feed.isDiscoveredOnly,
                   let disc = networkGuard.discoveredFeeders.first(where: { $0.deviceId.caseInsensitiveCompare(feed.deviceId) == .orderedSame }) {
                    Button {
                        try? networkGuard.connectDiscoveredFeeder(disc)
                        store.showToast("Connected \(disc.deviceId)!")
                        Task { await store.refreshAll() }
                    } label: {
                        Text("Save Feeder")
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8.5)
                            .background(p.sageBg)
                            .foregroundColor(p.sageInk)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                } else {
                    Button {
                        openHoneIn(for: feed)
                    } label: {
                        Label("Hone In", systemImage: "viewfinder")
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8.5)
                            .background(p.sageBg)
                            .foregroundColor(p.sageInk)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .padding(13)
        .background(p.surface)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(feed.isFavorite ? Color(hex: 0xF59E0B).opacity(0.55) : p.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: p.shadowColor, radius: 10, x: 0, y: 4)
    }

    private func unpairedDiscoveryBanner(palette p: SanctuaryPalette) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Have an AvianLens Feeder?")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(p.ink)
                Text("Auto-detect a feeder on your Wi-Fi to watch its live feed right here.")
                    .font(.system(size: 11.5))
                    .foregroundColor(p.inkSoft)
            }
            Spacer()
            Button {
                networkGuard.startLocalDiscovery()
            } label: {
                HStack(spacing: 5) {
                    if networkGuard.isScanningLAN {
                        ProgressView().scaleEffect(0.75)
                    } else {
                        Image(systemName: "dot.radiowaves.left.and.right")
                    }
                    Text(networkGuard.isScanningLAN ? "Finding..." : "Find Feeder")
                        .font(.system(size: 12, weight: .bold))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(p.sageBg)
                .foregroundColor(p.sageInk)
                .clipShape(Capsule())
            }
            .disabled(networkGuard.isScanningLAN)
        }
        .padding(13)
        .background(p.surface)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func liveOverlayBadgeText(feed: PreferredLiveCameraFeed) -> String {
        if !networkGuard.isOnWiFi { return "CELLULAR · \(feed.displayName)" }
        if isPaused { return "PAUSED · \(feed.displayName)" }
        if currentImage != nil { return "LIVE · \(feed.displayName) · \(lastLatencyMs)ms" }
        return feed.displayName
    }

    private func allCameraOptions() -> [PreferredLiveCameraFeed] {
        var result: [PreferredLiveCameraFeed] = []
        var seenIds = Set<String>()

        // Favorited paired feeders first, then remaining paired feeders
        let sortedPaired = networkGuard.pairedFeeders.sorted { lhs, rhs in
            if lhs.isFavorite != rhs.isFavorite { return lhs.isFavorite && !rhs.isFavorite }
            return false
        }
        for f in sortedPaired {
            seenIds.insert(f.deviceId.lowercased())
            result.append(PreferredLiveCameraFeed(
                deviceId: f.deviceId,
                displayName: f.displayName,
                cameraHost: networkGuard.localCameraHost(for: f) ?? "",
                isFavorite: f.isFavorite,
                pairedFeederId: f.id,
                isDiscoveredOnly: false
            ))
        }
        for d in networkGuard.discoveredFeeders {
            if !seenIds.contains(d.deviceId.lowercased()) {
                result.append(PreferredLiveCameraFeed(
                    deviceId: d.deviceId,
                    displayName: d.name,
                    cameraHost: d.host,
                    isFavorite: false,
                    pairedFeederId: nil,
                    isDiscoveredOnly: true
                ))
            }
        }
        return result
    }

    private func toggleFavorite(for feed: PreferredLiveCameraFeed) {
        if let paired = networkGuard.pairedFeeders.first(where: { $0.deviceId.caseInsensitiveCompare(feed.deviceId) == .orderedSame }) {
            networkGuard.toggleFavoriteFeeder(paired)
            let nowFav = !paired.isFavorite
            store.showToast(nowFav ? "⭐ \(paired.displayName) set as Favorite Home Feed" : "Removed \(paired.displayName) from Favorites")
        } else if let disc = networkGuard.discoveredFeeders.first(where: { $0.deviceId.caseInsensitiveCompare(feed.deviceId) == .orderedSame }) {
            try? networkGuard.connectDiscoveredFeeder(disc)
            networkGuard.toggleFavoriteFeeder(deviceId: disc.deviceId)
            store.showToast("⭐ Connected & favorited \(disc.deviceId)!")
            Task { await store.refreshAll() }
        }
    }

    private func openHoneIn(for feed: PreferredLiveCameraFeed) {
        if feed.isDiscoveredOnly,
           let disc = networkGuard.discoveredFeeders.first(where: { $0.deviceId.caseInsensitiveCompare(feed.deviceId) == .orderedSame }) {
            try? networkGuard.connectDiscoveredFeeder(disc)
            Task { await store.refreshAll() }
        }
        store.openLiveFeed(host: feed.cameraHost.isEmpty ? nil : feed.cameraHost)
    }

    private func runInlineStreamLoop() async {
        guard shouldStream else { return }
        guard let url = try? LocalNetworkGuard.validateLiveCameraPreviewURL(activeHost) else {
            errorHint = "Live stream requires a local Wi-Fi feeder address."
            return
        }

        statusHint = "Connecting to \(activeHost)..."
        feederInfo = try? await api.fetchLocalFeederInfo(cameraURL: url)

        while !Task.isCancelled && shouldStream {
            do {
                let start = Date()
                let data = try await api.fetchLiveCameraSnapshot(cameraURL: url)
                let elapsed = Int(Date().timeIntervalSince(start) * 1000)
                if let img = UIImage(data: data) {
                    currentImage = img
                    lastLatencyMs = elapsed
                    errorHint = nil
                }
                try? await Task.sleep(nanoseconds: 380_000_000)
            } catch {
                if Task.isCancelled { break }
                errorHint = "Waiting for feeder at \(activeHost) (sleeping or off Wi-Fi)..."
                try? await Task.sleep(nanoseconds: 2_500_000_000)
            }
        }
    }

    private func snapAndIdentify(host: String) async {
        isUploading = true
        defer { isUploading = false }
        do {
            let url = try LocalNetworkGuard.validateLiveCameraPreviewURL(host)
            let raw = try await api.triggerBenchCameraUpload(cameraURL: url)
            let friendly = AvianLensAPI.formatFriendlyUploadReadout(raw)
            store.showToast(friendly)
            await store.refreshAll()
        } catch {
            store.showToast(error.localizedDescription)
        }
    }
}
