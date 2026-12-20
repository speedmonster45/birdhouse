import SwiftUI

struct FeedView: View {
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var audioService: BirdAudioRecorderService
    @EnvironmentObject var flags: FeatureFlagStore
    @EnvironmentObject var networkGuard: LocalNetworkGuard
    @EnvironmentObject var store: AvianLensStore

    @State private var searchQuery: String = ""
    @State private var activeFilter: String = "all"
    @State private var selectedSighting: Sighting?
    @State private var promoteDialogOpen = false
    @State private var promoteSpeciesInput = ""

    var body: some View {
        let p = theme.palette
        let allSightings = store.effectiveSightings
        let filtered = filteredSightings(from: allSightings)

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ParallaxScrollTracker()
                HomeLiveFeedCard()
                BentoStatsView()

                if flags.devActivityForecast {
                    devActivityForecastCard(allSightings: allSightings, palette: p)
                }

                if flags.devBirdSchedules {
                    BirdScheduleCardView()
                }

                if let rejected = store.lastRejected {
                    rejectedBanner(rejected, palette: p)
                }

                // Search & Filter Toolbar
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(p.inkSoft)
                        TextField("Search species, songs, or field notes...", text: $searchQuery)
                            .font(.system(size: 14))
                            .foregroundColor(p.ink)
                        if !searchQuery.isEmpty {
                            Button {
                                searchQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(p.inkSoft)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(p.surface)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(p.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            filterPill(id: "all", label: "All (\(allSightings.count))", palette: p)
                            filterPill(
                                id: "fav",
                                label: "♥ Favorites (\(allSightings.filter(\.favorite).count))",
                                palette: p
                            )
                            let audioCount = allSightings.filter { $0.mediaType == .audio }.count
                            if audioCount > 0 {
                                filterPill(id: "audio", label: "🎵 Bird Songs (\(audioCount))", palette: p)
                            }
                            let photoCount = allSightings.filter { $0.mediaType == .photo }.count
                            if photoCount > 0 && audioCount > 0 {
                                filterPill(id: "photo", label: "📷 Photos (\(photoCount))", palette: p)
                            }
                            let topSpecies = Array(NSOrderedSet(array: allSightings.map(\.displaySpecies)).compactMap { $0 as? String }.prefix(5))
                            ForEach(topSpecies, id: \.self) { sp in
                                filterPill(id: "sp:\(sp)", label: sp, palette: p)
                            }
                        }
                    }
                }
                .tourTarget(.feedToolbar)

                if filtered.isEmpty {
                    emptyFeedCard(palette: p)
                } else {
                    LazyVStack(spacing: 14) {
                        ForEach(filtered) { sighting in
                            sightingCard(sighting, palette: p)
                        }
                    }
                }
            }
            .padding(14)
        }
        .scrollDisabled(store.tourOpen)
        .refreshable {
            await store.refreshAll()
        }
        .sheet(item: $selectedSighting) { item in
            SightingDetailSheet(sighting: item)
        }
        .alert("Save Bench Photo", isPresented: $promoteDialogOpen) {
            TextField("Species name", text: $promoteSpeciesInput)
            Button("Save") {
                let name = promoteSpeciesInput.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty {
                    Task { await store.promoteRejected(speciesName: name) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter the bird species name to override the AI filter and save this photo.")
        }
    }

    private func filteredSightings(from list: [Sighting]) -> [Sighting] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return list.filter { s in
            if activeFilter == "fav" && !s.favorite { return false }
            if activeFilter == "audio" && s.mediaType != .audio { return false }
            if activeFilter == "photo" && s.mediaType != .photo { return false }
            if activeFilter.hasPrefix("sp:") {
                let target = String(activeFilter.dropFirst(3))
                if s.displaySpecies != target { return false }
            }
            if !q.isEmpty {
                let hay = "\(s.displaySpecies) \(s.fieldNote) \(s.userNotes) \(s.behavior) \(s.locationLabel)".lowercased()
                if !hay.contains(q) { return false }
            }
            return true
        }
    }

    private func filterPill(id: String, label: String, palette p: SanctuaryPalette) -> some View {
        let isActive = activeFilter == id
        return Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                activeFilter = id
            }
        } label: {
            Text(label)
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(isActive ? p.ink : p.surface)
                .foregroundColor(isActive ? p.bg : p.inkSoft)
                .overlay(Capsule().stroke(isActive ? p.ink : p.border, lineWidth: 1))
                .clipShape(Capsule())
        }
    }

    private func rejectedBanner(_ r: RejectedPreview, palette p: SanctuaryPalette) -> some View {
        let pct = Int((r.confidence * 100).rounded())
        let gate = Int((r.threshold * 100).rounded())
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                if let url = URL(string: r.previewURL) {
                    AsyncImage(url: url) { img in
                        img.resizable().scaledToFill()
                    } placeholder: {
                        Color.black.opacity(0.2)
                    }
                    .frame(width: 86, height: 66)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("🛡️ Filtered Out (\(pct)% < \(gate)% Gate)")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(p.ink)
                    Text("Top guess: \(r.species) (\(pct)%). Not added to Feed or Life List.")
                        .font(.system(size: 12))
                        .foregroundColor(p.inkSoft)
                }
            }
            HStack(spacing: 8) {
                Button("Save Anyway (Manual ID)") {
                    promoteSpeciesInput = r.species
                    promoteDialogOpen = true
                }
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(p.surfaceAlt)
                .foregroundColor(p.ink)
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(p.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 9))

                Button("Dismiss") {
                    store.lastRejected = nil
                }
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(p.accent.opacity(0.14))
                .foregroundColor(p.accent)
                .clipShape(RoundedRectangle(cornerRadius: 9))
            }
        }
        .padding(14)
        .background(p.surface)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.amber, lineWidth: 1.5))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: p.shadowColor, radius: 10, x: 0, y: 4)
    }

    private func sightingCard(_ s: Sighting, palette p: SanctuaryPalette) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Media Header (Photo OR Audio Song Banner)
            ZStack(alignment: .top) {
                if s.mediaType == .audio {
                    audioCardHero(s, palette: p)
                } else {
                    SightingPhotoView(imagePath: s.imagePath, hubURL: store.networkGuard.activeHubURL)
                        .frame(height: 224)
                        .frame(maxWidth: .infinity)
                        .clipped()
                }

                // Top Badges Overlay (Confidence pill + Dev Rarity XP + DEMO tag + Favorite Heart)
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            let confText: String = {
                                if s.mediaType == .audio {
                                    return "🎵 \(s.confidencePercent)% acoustic"
                                }
                                if flags.variant(for: "confidence_display") == "B" {
                                    return "\(s.confidencePercent >= 92 ? "Verified High" : "Verified") · \(s.confidencePercent)%"
                                }
                                return "\(s.confidencePercent)% match"
                            }()
                            Text(confText)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(Color(hex: 0x9BE8C5))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color(hex: 0x102A25, alpha: 0.86))
                                .clipShape(Capsule())

                            if s.isLocalOnly {
                                Text("ON-THE-GO")
                                    .font(.system(size: 10, weight: .heavy))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(p.brand)
                                    .clipShape(Capsule())
                            }
                        }

                        if flags.devRarityBadges {
                            let rarity = DevFieldGuideHelper.rarity(for: s.displaySpecies)
                            let isGoldB = flags.variant(for: "rarity_badge_style") == "B"
                            Button {
                                flags.trackEvent(
                                    experiment: "rarity_badge_style",
                                    eventName: isGoldB ? "xp_badge_click" : "pill_click"
                                )
                                store.showToast("\(rarity.icon) \(s.displaySpecies): \(rarity.tier) (+\(rarity.xp) XP)")
                            } label: {
                                if isGoldB {
                                    Text("\(rarity.icon) +\(rarity.xp) XP · \(rarity.tier)")
                                        .font(.system(size: 10.5, weight: .black))
                                        .foregroundColor(Color(hex: 0x1A1305))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(
                                            LinearGradient(
                                                colors: [Color(hex: 0xFBBF24), Color(hex: 0xD97706)],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                        .clipShape(Capsule())
                                } else {
                                    Text("\(rarity.icon) \(rarity.tier)")
                                        .font(.system(size: 10.5, weight: .bold))
                                        .foregroundColor(Color(hex: 0xD7F5E5))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color(hex: 0x1C3A2F, alpha: 0.88))
                                        .clipShape(Capsule())
                                }
                            }
                        }
                    }

                    Spacer()

                    HStack(spacing: 6) {
                        if s.isSample {
                            Text("DEMO")
                                .font(.system(size: 10.5, weight: .heavy))
                                .foregroundColor(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(p.amber.opacity(0.92))
                                .clipShape(Capsule())
                        }

                        Button {
                            Task { await store.toggleFavorite(for: s) }
                        } label: {
                            Image(systemName: s.favorite ? "heart.fill" : "heart")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 34, height: 34)
                                .background(s.favorite ? p.accent : Color(hex: 0x102A25, alpha: 0.72))
                                .clipShape(Circle())
                        }
                    }
                }
                .padding(11)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                selectedSighting = s
            }

            // Card Body
            VStack(alignment: .leading, spacing: 6) {
                Text(s.displaySpecies)
                    .font(SanctuaryFont.serif(19, weight: .bold))
                    .foregroundColor(p.ink)

                HStack(spacing: 6) {
                    Text(s.formattedDate)
                    if s.mediaType == .audio {
                        Text("• \(String(format: "%.1fs", max(1.0, s.audioDurationSec)))")
                        if !s.locationLabel.isEmpty {
                            Text("• \(s.locationLabel)")
                        }
                    } else if s.distanceMm > 0 {
                        Text("• \(s.distanceMm) mm")
                    }
                }
                .font(.system(size: 12))
                .foregroundColor(p.inkSoft)
                .lineLimit(1)

                Text(s.userNotes.isEmpty ? (s.fieldNote.isEmpty ? s.behavior : s.fieldNote) : s.userNotes)
                    .font(.system(size: 13.5))
                    .foregroundColor(p.ink)
                    .lineLimit(3)
                    .padding(.vertical, 3)

                Divider().overlay(p.border)

                HStack {
                    Text(s.isSample ? "Sample tour card" : (s.mediaType == .audio ? "Bird Song Catch" : AvianLensAPI.friendlyTriggerLabel(s.triggerReason)))
                        .font(.system(size: 12))
                        .foregroundColor(p.inkSoft)
                    Spacer()
                    Button("Details & Edit →") {
                        selectedSighting = s
                    }
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(p.accent)
                }
                .padding(.top, 4)
            }
            .padding(14)
            .contentShape(Rectangle())
            .onTapGesture {
                selectedSighting = s
            }
        }
        .background(p.surface)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(p.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: p.shadowColor, radius: 12, x: 0, y: 5)
    }

    private func audioCardHero(_ s: Sighting, palette p: SanctuaryPalette) -> some View {
        let isPlaying = audioService.playingSightingId == s.id
        let profile = BirdCatalog.shared.profile(for: s.displaySpecies)
        let heroAccent = profile.map { Color(hex: $0.accentHex) } ?? p.accent

        return ZStack {
            if !s.imagePath.isEmpty {
                SightingPhotoView(imagePath: s.imagePath, hubURL: store.networkGuard.activeHubURL)
                    .frame(height: 196)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .overlay(Color.black.opacity(0.32))
            } else {
                LinearGradient(
                    colors: [p.brandDeep, heroAccent.opacity(0.75)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            VStack(spacing: 12) {
                Spacer(minLength: 28)
                HStack(spacing: 4) {
                    ForEach(0..<22, id: \.self) { idx in
                        let seed = Double((idx * 17 + s.id.count * 7) % 10) / 10.0
                        let barH = CGFloat(14 + seed * 42)
                        Capsule()
                            .fill(Color.white.opacity(isPlaying ? 0.92 : 0.45))
                            .frame(width: 5, height: isPlaying ? barH : barH * 0.65)
                            .animation(.easeInOut(duration: 0.3), value: isPlaying)
                    }
                }
                .frame(height: 58)

                Button {
                    audioService.togglePlayback(
                        sightingId: s.id,
                        localFilename: s.localAudioFilename,
                        remoteURL: store.resolvedAudioURL(for: s.audioPath)
                    )
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                        Text(isPlaying ? "Stop Song" : "Play Bird Song (\(String(format: "%.1fs", max(1.0, s.audioDurationSec))))")
                    }
                    .font(.system(size: 12.5, weight: .bold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.2))
                    .foregroundColor(.white)
                    .clipShape(Capsule())
                }
                Spacer(minLength: 10)
            }
        }
        .frame(height: 176)
        .frame(maxWidth: .infinity)
    }

    private func devActivityForecastCard(allSightings: [Sighting], palette p: SanctuaryPalette) -> some View {
        let nowHr = Calendar.current.component(.hour, from: Date())
        let variant = flags.variant(for: "forecast_card_style")
        let nextPeak = nowHr < 8 ? "6:30–8:30 AM Dawn Chorus" : (nowHr < 17 ? "5:15–6:45 PM Golden Hour" : "Tomorrow 6:30 AM Dawn Rush")
        let seedDays = max(1, 5 - min(4, allSightings.count / 8))
        let curve = [10, 8, 7, 6, 12, 34, 78, 92, 84, 62, 48, 38, 34, 36, 44, 66, 82, 88, 56, 22, 12, 10, 8, 8]

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(flags.isDevOrBetaBuild ? "🧪 DEV A/B · VAR \(variant)" : "ACTIVITY FORECAST")
                    .font(.system(size: 9.5, weight: .black))
                    .foregroundColor(p.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(p.accent.opacity(0.14))
                    .clipShape(Capsule())
                Spacer()
                Text("Seed ETA: \(seedDays)d")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(p.inkSoft)
            }

            if variant == "A" {
                Button {
                    flags.trackEvent(experiment: "forecast_card_style", eventName: "banner_click")
                    store.showToast("Prime Window logged (Variant A)")
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("🌅 Prime Birding Window")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(p.ink)
                            Text(nextPeak)
                                .font(.system(size: 12.5))
                                .foregroundColor(p.inkSoft)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(p.accent)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("📈 6-Hour Activity Forecast • \(nextPeak)")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(p.ink)

                    HStack(spacing: 6) {
                        ForEach(0..<6, id: \.self) { offset in
                            let hr = (nowHr + offset) % 24
                            let prob = curve[hr]
                            let lbl = hr == 0 ? "12a" : (hr == 12 ? "12p" : (hr > 12 ? "\(hr - 12)p" : "\(hr)a"))
                            let isPeak = prob >= 75
                            Button {
                                flags.trackEvent(experiment: "forecast_card_style", eventName: "hour_slot_click")
                                store.showToast("\(lbl): \(prob)% backyard activity chance")
                            } label: {
                                VStack(spacing: 4) {
                                    Text(lbl)
                                        .font(.system(size: 10.5, weight: .bold))
                                        .foregroundColor(p.inkSoft)
                                    GeometryReader { geo in
                                        ZStack(alignment: .bottom) {
                                            Capsule().fill(p.border)
                                            Capsule()
                                                .fill(isPeak ? p.accent : p.brand)
                                                .frame(height: max(5, geo.size.height * CGFloat(prob) / 100.0))
                                        }
                                    }
                                    .frame(width: 10, height: 34)
                                    Text("\(prob)%")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(isPeak ? p.accent : p.ink)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(isPeak ? p.accent.opacity(0.11) : p.surfaceAlt)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(isPeak ? p.accent : p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(p.surface)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: p.shadowColor, radius: 8, x: 0, y: 3)
    }

    private func emptyFeedCard(palette p: SanctuaryPalette) -> some View {
        VStack(spacing: 12) {
            Text("No verified bird sightings yet")
                .font(SanctuaryFont.serif(18, weight: .bold))
                .foregroundColor(p.ink)
            Text("Only clear matches ≥ \(Int(store.minConfidencePct))% appear here. Catch a bird song on the go or connect to your home feeder!")
                .font(.system(size: 13.5))
                .foregroundColor(p.inkSoft)
                .multilineTextAlignment(.center)
            Button {
                store.selectedTab = .listen
            } label: {
                Label("Catch a Bird Song", systemImage: "waveform.badge.mic")
                    .font(.system(size: 13.5, weight: .bold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(p.accent)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 11))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .padding(.horizontal, 18)
        .background(p.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(p.border, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

struct SightingPhotoView: View {
    let imagePath: String
    let hubURL: String

    var body: some View {
        if imagePath.hasPrefix("bundle://") {
            let name = String(imagePath.dropFirst("bundle://".count))
            if let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
               let uiImg = UIImage(contentsOfFile: url.path) {
                Image(uiImage: uiImg)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder
            }
        } else if imagePath.hasPrefix("localfile://") {
            let fname = String(imagePath.dropFirst("localfile://".count))
            let fileURL = AvianLensStore.localPhotoURL(for: fname)
            if let uiImg = UIImage(contentsOfFile: fileURL.path) {
                Image(uiImage: uiImg)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder
            }
        } else if let remoteURL = resolveURL() {
            AsyncImage(url: remoteURL) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                case .empty:
                    ZStack {
                        Color(hex: 0x102A25)
                        ProgressView().tint(.white)
                    }
                default:
                    placeholder
                }
            }
        } else {
            placeholder
        }
    }

    private func resolveURL() -> URL? {
        if imagePath.isEmpty { return nil }
        if imagePath.hasPrefix("http://") || imagePath.hasPrefix("https://") {
            return URL(string: imagePath)
        }
        return URL(string: "\(hubURL)\(imagePath)")
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x102A25), Color(hex: 0x1A433B)], startPoint: .top, endPoint: .bottom)
            Text("🐦").font(.system(size: 44))
        }
    }
}
