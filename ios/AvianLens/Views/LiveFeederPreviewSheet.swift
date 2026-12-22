import SwiftUI
import UIKit

/// Live local-network ESP32-S3 bird feeder check-in sheet (`http://<lan-ip>/snap`, `/info`, `POST /upload`).
/// Supports smooth Live Video (~5 fps) and Eco (1 fps) modes, automatic `_avianlens._tcp` Wi-Fi discovery,
/// and a solar deep-sleep check-in fallback. Strictly enforces private LAN addresses via `LocalNetworkGuard`.
struct LiveFeederPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var networkGuard: LocalNetworkGuard
    @EnvironmentObject var store: AvianLensStore

    enum StreamMode: String, CaseIterable {
        case liveVideo = "Live Video (~5 fps)"
        case eco = "Eco (1 fps)"

        var frameDelayNs: UInt64 {
            switch self {
            case .liveVideo: return 180_000_000
            case .eco: return 1_200_000_000
            }
        }
    }

    @State private var cameraAddress: String = ""
    @State private var streamMode: StreamMode = .liveVideo
    @State private var currentImage: UIImage?
    @State private var feederInfo: LocalFeederInfoResponse?
    @State private var isStreaming: Bool = true
    @State private var isUploading: Bool = false
    @State private var statusText: String = "Tap Scan Wi-Fi or enter your feeder's local IP to watch live."
    @State private var errorText: String?
    @State private var lastFrameBytes: Int = 0
    @State private var lastLatencyMs: Int = 0
    @State private var uploadResultText: String?
    @State private var streamTask: Task<Void, Never>?
    @State private var zoomScale: CGFloat = 1.0
    @State private var lastZoomScale: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
    @State private var lastPanOffset: CGSize = .zero

    private let api = AvianLensAPI()

    private var matchingPairedFeeder: PairedFeeder? {
        if let info = feederInfo,
           let match = networkGuard.pairedFeeders.first(where: { $0.deviceId.caseInsensitiveCompare(info.deviceId) == .orderedSame }) {
            return match
        }
        let cleanAddr = cameraAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanAddr.isEmpty,
           let match = networkGuard.pairedFeeders.first(where: {
               $0.lastVerifiedLocalIP == cleanAddr || networkGuard.localCameraHost(for: $0) == cleanAddr
           }) {
            return match
        }
        return networkGuard.activeFeeder
    }

    var body: some View {
        let p = theme.palette

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Live Feed Viewport FIRST so "Hone In" opens straight to the camera (Pinch/Double-Tap to Zoom up to 4x!)
                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color(hex: 0x0E1B18))
                            .frame(minHeight: 290)

                        if let img = currentImage {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFit()
                                .scaleEffect(zoomScale)
                                .offset(panOffset)
                                .gesture(
                                    MagnificationGesture()
                                        .onChanged { value in
                                            let next = min(max(lastZoomScale * value, 1.0), 4.0)
                                            zoomScale = next
                                            if next <= 1.01 { panOffset = .zero; lastPanOffset = .zero }
                                        }
                                        .onEnded { _ in
                                            lastZoomScale = zoomScale
                                        }
                                )
                                .simultaneousGesture(
                                    DragGesture()
                                        .onChanged { value in
                                            guard zoomScale > 1.01 else { return }
                                            panOffset = CGSize(
                                                width: lastPanOffset.width + value.translation.width,
                                                height: lastPanOffset.height + value.translation.height
                                            )
                                        }
                                        .onEnded { _ in
                                            lastPanOffset = panOffset
                                        }
                                )
                                .onTapGesture(count: 2) {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                        if zoomScale > 1.05 {
                                            resetZoom()
                                        } else {
                                            zoomScale = 2.5
                                            lastZoomScale = 2.5
                                        }
                                    }
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .padding(4)
                        } else {
                            VStack(spacing: 10) {
                                Image(systemName: "video.badge.waveform")
                                    .font(.system(size: 36))
                                    .foregroundColor(Color(hex: 0x7BA399))
                                Text(statusText)
                                    .font(.system(size: 13))
                                    .foregroundColor(Color(hex: 0xB8CEC8))
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 20)
                            }
                        }

                        // Live overlay pill + Solar/Power & RSSI badge + Zoom indicator
                        if currentImage != nil {
                            VStack {
                                HStack {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(isStreaming ? Color(hex: 0xEF4444) : p.amber)
                                            .frame(width: 8, height: 8)
                                        Text(isStreaming ? "LIVE · \(lastLatencyMs)ms · \(lastFrameBytes / 1024)KB" : "PAUSED")
                                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                            .foregroundColor(.white)
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(Color.black.opacity(0.68))
                                    .clipShape(Capsule())

                                    Spacer()

                                    if let info = feederInfo {
                                        Text("\(info.shortPowerBadge) · \(info.rssi) dBm")
                                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 5)
                                            .background(Color.black.opacity(0.68))
                                            .clipShape(Capsule())
                                    }
                                }
                                .padding(10)

                                Spacer()

                                HStack {
                                    if zoomScale > 1.05 {
                                        Button {
                                            withAnimation(.spring(response: 0.25)) {
                                                resetZoom()
                                            }
                                        } label: {
                                            Text(String(format: "%.1fx · Reset Zoom", zoomScale))
                                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                                .foregroundColor(.white)
                                                .padding(.horizontal, 9)
                                                .padding(.vertical, 5)
                                                .background(Color.black.opacity(0.72))
                                                .clipShape(Capsule())
                                        }
                                    } else {
                                        Text("Pinch or double-tap to hone in")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundColor(.white.opacity(0.85))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(Color.black.opacity(0.55))
                                            .clipShape(Capsule())
                                    }
                                    Spacer()
                                }
                                .padding(10)
                            }
                        }
                    }
                    .clipped()

                    if let errorText {
                        Text(errorText)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(.red)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.red.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    // Primary Camera Actions right under the video
                    HStack(spacing: 10) {
                        Button {
                            isStreaming.toggle()
                            if isStreaming {
                                startStreamLoop()
                            } else {
                                streamTask?.cancel()
                            }
                        } label: {
                            Label(isStreaming ? "Pause Feed" : "Resume Feed", systemImage: isStreaming ? "pause.fill" : "play.fill")
                                .font(.system(size: 13.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(p.surfaceAlt)
                                .foregroundColor(p.ink)
                                .overlay(RoundedRectangle(cornerRadius: 11).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                        }

                        Button {
                            Task { await fetchSingleFrame() }
                        } label: {
                            Label("Snap Frame", systemImage: "camera.viewfinder")
                                .font(.system(size: 13.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(p.surfaceAlt)
                                .foregroundColor(p.ink)
                                .overlay(RoundedRectangle(cornerRadius: 11).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                        }
                    }

                    // 1-Tap Snap & Identify Bird on Backend
                    Button {
                        Task { await triggerUploadAndClassify() }
                    } label: {
                        HStack(spacing: 8) {
                            if isUploading { ProgressView().tint(.white) }
                            Image(systemName: "sparkles")
                            Text(isUploading ? "Identifying Bird..." : "Snap & Identify Bird Now")
                                .font(.system(size: 14, weight: .bold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(isUploading ? p.inkSoft.opacity(0.4) : p.accent)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(isUploading || cameraAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    // Compact Camera Switcher & Stream Rate Card below the viewport
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("CAMERA & STREAM MODE")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(p.inkSoft)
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
                                    Text(networkGuard.isScanningLAN ? "Scanning..." : "Find Feeder")
                                        .font(.system(size: 11.5, weight: .bold))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(p.sageBg)
                                .foregroundColor(p.sageInk)
                                .clipShape(Capsule())
                            }
                            .disabled(networkGuard.isScanningLAN)
                        }

                        if !networkGuard.pairedFeeders.isEmpty || !networkGuard.discoveredFeeders.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(networkGuard.pairedFeeders) { paired in
                                        let host = networkGuard.localCameraHost(for: paired) ?? ""
                                        let isSelected = !host.isEmpty && (cameraAddress == host || cameraAddress == "http://\(host)")
                                        Button {
                                            if !host.isEmpty {
                                                cameraAddress = host
                                                networkGuard.lastBenchCameraIP = host
                                                resetZoom()
                                                saveAndRestartStream()
                                            } else {
                                                networkGuard.startLocalDiscovery()
                                            }
                                        } label: {
                                            HStack(spacing: 5) {
                                                if paired.isFavorite {
                                                    Image(systemName: "star.fill")
                                                        .font(.system(size: 10))
                                                        .foregroundColor(isSelected ? Color(hex: 0xFDE047) : Color(hex: 0xF59E0B))
                                                } else {
                                                    Circle()
                                                        .fill(host.isEmpty ? p.amber : Color(hex: 0x4ADE80))
                                                        .frame(width: 7, height: 7)
                                                }
                                                Text(paired.displayName)
                                                    .font(.system(size: 12, weight: .bold))
                                            }
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(isSelected ? p.accent : p.surfaceAlt)
                                            .foregroundColor(isSelected ? .white : p.ink)
                                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(isSelected ? p.accent : p.border, lineWidth: 1))
                                            .clipShape(RoundedRectangle(cornerRadius: 9))
                                        }
                                    }

                                    ForEach(networkGuard.discoveredFeeders.filter { disc in
                                        !networkGuard.pairedFeeders.contains(where: { $0.deviceId.caseInsensitiveCompare(disc.deviceId) == .orderedSame })
                                    }) { feeder in
                                        let isSelected = cameraAddress == feeder.host || cameraAddress == feeder.cameraBaseURL
                                        Button {
                                            cameraAddress = feeder.host
                                            networkGuard.lastBenchCameraIP = feeder.host
                                            resetZoom()
                                            saveAndRestartStream()
                                        } label: {
                                            HStack(spacing: 6) {
                                                Circle()
                                                    .fill(Color(hex: 0x4ADE80))
                                                    .frame(width: 7, height: 7)
                                                Text(feeder.deviceId)
                                                    .font(.system(size: 12, weight: .bold))
                                                Text(feeder.host)
                                                    .font(.system(size: 10.5, design: .monospaced))
                                                    .opacity(0.85)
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

                        if !networkGuard.isOnWiFi {
                            HStack(spacing: 8) {
                                Image(systemName: "icloud.fill")
                                    .foregroundColor(Color(hex: 0x38BDF8))
                                Text("You're on cellular. Your cloud bird feed stays synced anywhere; live video streams when you're on home Wi-Fi.")
                                    .font(.system(size: 12))
                                    .foregroundColor(p.inkSoft)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(p.surfaceAlt)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }

                        if AppEnvironment.isDevApp {
                            HStack(spacing: 8) {
                                TextField("Dev Local Camera IP (e.g. 192.168.86.157)", text: $cameraAddress)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .keyboardType(.URL)
                                    .padding(10)
                                    .background(p.bg)
                                    .foregroundColor(p.ink)
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))

                                Button {
                                    saveAndRestartStream()
                                } label: {
                                    Text("Watch")
                                        .font(.system(size: 13, weight: .bold))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 10)
                                        .background(p.accent)
                                        .foregroundColor(.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }

                        Picker("Stream Mode", selection: $streamMode) {
                            ForEach(StreamMode.allCases, id: \.self) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(14)
                    .background(p.surface)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    // Solar Deep-Sleep Check-In Info & Fallback
                    if networkGuard.canRemoteControlActiveFeeder {
                        Button {
                            Task { await store.queueRemoteSnapshot() }
                        } label: {
                            Label("Feeder in Solar Sleep? Queue Next-Wake Check-In", systemImage: "moon.stars.fill")
                                .font(.system(size: 12.5, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(p.surface)
                                .foregroundColor(p.inkSoft)
                                .overlay(RoundedRectangle(cornerRadius: 11).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                        }
                    }

                    if let uploadResultText {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("CAPTURE RESULT")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(p.sageInk)
                            Text(uploadResultText)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundColor(p.ink)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(p.sageBg)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(p.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(14)
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Live Feeder Feed")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let feeder = matchingPairedFeeder {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            networkGuard.toggleFavoriteFeeder(feeder)
                            store.showToast(!feeder.isFavorite ? "⭐ Favorited \(feeder.displayName) for Home Screen" : "Unfavorited \(feeder.displayName)")
                        } label: {
                            Image(systemName: feeder.isFavorite ? "star.fill" : "star")
                                .foregroundColor(feeder.isFavorite ? Color(hex: 0xF59E0B) : p.inkSoft)
                        }
                        .accessibilityLabel(feeder.isFavorite ? "Unfavorite Feeder" : "Favorite Feeder for Home Screen")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        streamTask?.cancel()
                        store.focusedLiveFeederHost = nil
                        dismiss()
                    }
                    .foregroundColor(p.accent)
                }
            }
            .onAppear {
                networkGuard.startLocalDiscovery()
                if let focused = store.focusedLiveFeederHost, !focused.isEmpty {
                    cameraAddress = focused
                } else if cameraAddress.isEmpty {
                    // v1.6.0 priority: first favorited feeder -> first paired feeder -> first discovered LAN feeder
                    if let preferred = networkGuard.preferredLiveFeed, !preferred.cameraHost.isEmpty {
                        cameraAddress = preferred.cameraHost
                    } else if let firstDiscovered = networkGuard.discoveredFeeders.first {
                        cameraAddress = firstDiscovered.host
                    } else if !networkGuard.lastBenchCameraIP.isEmpty {
                        cameraAddress = networkGuard.lastBenchCameraIP
                    } else if let localIP = networkGuard.activeFeeder?.lastVerifiedLocalIP, !localIP.isEmpty {
                        cameraAddress = localIP
                    }
                }
                if !cameraAddress.isEmpty {
                    startStreamLoop()
                }
            }
            .onChange(of: networkGuard.discoveredFeeders) { _, feeders in
                if cameraAddress.isEmpty {
                    if let preferred = networkGuard.preferredLiveFeed, !preferred.cameraHost.isEmpty {
                        cameraAddress = preferred.cameraHost
                        saveAndRestartStream()
                    } else if let first = feeders.first {
                        cameraAddress = first.host
                        saveAndRestartStream()
                    }
                }
            }
            .onDisappear {
                streamTask?.cancel()
                store.focusedLiveFeederHost = nil
            }
        }
    }

    private func resetZoom() {
        zoomScale = 1.0
        lastZoomScale = 1.0
        panOffset = .zero
        lastPanOffset = .zero
    }

    private func saveAndRestartStream() {
        let trimmed = cameraAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let valid = try LocalNetworkGuard.validateLiveCameraPreviewURL(trimmed)
            networkGuard.lastBenchCameraIP = valid.host ?? trimmed
            errorText = nil
            isStreaming = true
            startStreamLoop()
        } catch {
            streamTask?.cancel()
            errorText = error.localizedDescription
        }
    }

    private func startStreamLoop() {
        streamTask?.cancel()
        streamTask = Task {
            if let url = try? LocalNetworkGuard.validateLiveCameraPreviewURL(cameraAddress) {
                feederInfo = try? await api.fetchLocalFeederInfo(cameraURL: url)
            }
            while !Task.isCancelled && isStreaming {
                await fetchSingleFrame()
                try? await Task.sleep(nanoseconds: streamMode.frameDelayNs)
            }
        }
    }

    private func fetchSingleFrame() async {
        do {
            let url = try LocalNetworkGuard.validateLiveCameraPreviewURL(cameraAddress)
            let start = Date()
            let data = try await api.fetchLiveCameraSnapshot(cameraURL: url)
            let elapsedMs = Int(Date().timeIntervalSince(start) * 1000)
            if let img = UIImage(data: data) {
                currentImage = img
                lastFrameBytes = data.count
                lastLatencyMs = elapsedMs
                errorText = nil
                statusText = "Live from \(url.absoluteString)/snap"
            } else {
                errorText = "Received non-JPEG response (\(data.count) bytes) from \(url.absoluteString)/snap."
            }
        } catch {
            if !Task.isCancelled {
                errorText = error.localizedDescription
            }
        }
    }

    private func triggerUploadAndClassify() async {
        isUploading = true
        defer { isUploading = false }
        do {
            let url = try LocalNetworkGuard.validateLiveCameraPreviewURL(cameraAddress)
            let responseText = try await api.triggerBenchCameraUpload(cameraURL: url)
            let friendly = AvianLensAPI.formatFriendlyUploadReadout(responseText)
            uploadResultText = friendly
            errorText = nil
            store.showToast(friendly)
            await store.refreshAll()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
