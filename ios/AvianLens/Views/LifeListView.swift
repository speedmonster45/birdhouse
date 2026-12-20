import SwiftUI

struct LifeListView: View {
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var audioService: BirdAudioRecorderService
    @EnvironmentObject var store: AvianLensStore

    @State private var selectedSpeciesSighting: Sighting?

    private let badgeColumns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        let p = theme.palette
        let sightings = store.effectiveSightings
        let lifelist = store.effectiveLifeList
        let uniqueCount = lifelist.count
        let target = uniqueCount < 10 ? 10 : (uniqueCount < 25 ? 25 : 50)
        let progress = min(1.0, Double(uniqueCount) / Double(target))
        let rank: String = {
            if uniqueCount == 0 { return "Sanctuary Ready" }
            if uniqueCount < 3 { return "Backyard Spotter" }
            if uniqueCount < 10 { return "Field Naturalist" }
            return "Master Ornithologist"
        }()

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ParallaxScrollTracker()
                // Yard Milestone Tracker Panel
                VStack(alignment: .leading, spacing: 10) {
                    Text("Yard & Trail Milestone Tracker")
                        .font(SanctuaryFont.serif(19, weight: .bold))
                        .foregroundColor(p.ink)
                    Text("Build your unified ornithology life list — both backyard feeder visits and on-the-go bird songs count.")
                        .font(.system(size: 13))
                        .foregroundColor(p.inkSoft)

                    HStack {
                        Text(rank)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(p.ink)
                        Spacer()
                        Text("\(uniqueCount) / \(target) species")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(p.inkSoft)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(p.surfaceAlt)
                            Capsule()
                                .fill(LinearGradient(colors: [Color(hex: 0x1E7A56), Color(hex: 0xE89B2D)], startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(8, geo.size.width * CGFloat(progress)))
                                .animation(.easeOut(duration: 0.45), value: progress)
                        }
                    }
                    .frame(height: 12)

                    LazyVGrid(columns: badgeColumns, spacing: 8) {
                        ForEach(computeBadges(sightings: sightings, lifelist: lifelist), id: \.title) { badge in
                            VStack(spacing: 4) {
                                Text(badge.icon).font(.system(size: 20))
                                Text(badge.title)
                                    .font(.system(size: 11.5, weight: .bold))
                                    .lineLimit(1)
                                Text(badge.desc)
                                    .font(.system(size: 10))
                                    .lineLimit(1)
                                    .opacity(0.85)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 6)
                            .background(badge.unlocked ? p.sageBg : p.surfaceAlt)
                            .foregroundColor(badge.unlocked ? p.sageInk : p.inkSoft)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(badge.unlocked ? p.sageInk.opacity(0.3) : p.border, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .opacity(badge.unlocked ? 1.0 : 0.52)
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(16)
                .background(p.surface)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: p.shadowColor, radius: 10, x: 0, y: 4)
                .tourTarget(.milestonePanel)

                // 24-Hour Peak Visiting Hours Chart
                VStack(alignment: .leading, spacing: 10) {
                    Text("24-Hour Peak Visiting Hours")
                        .font(SanctuaryFont.serif(19, weight: .bold))
                        .foregroundColor(p.ink)
                    Text("Discover when birds visit your feeder or sing most actively.")
                        .font(.system(size: 13))
                        .foregroundColor(p.inkSoft)

                    let hours = store.hourlyHistogram
                    let maxH = max(1, hours.max() ?? 1)
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(0..<24, id: \.self) { hr in
                            let cnt = hours[hr]
                            let ratio = cnt == 0 ? 0.05 : max(0.14, Double(cnt) / Double(maxH))
                            RoundedRectangle(cornerRadius: 4)
                                .fill(
                                    cnt == 0
                                        ? AnyShapeStyle(p.surfaceAlt)
                                        : AnyShapeStyle(LinearGradient(colors: [p.accent, p.amber], startPoint: .top, endPoint: .bottom))
                                )
                                .frame(height: max(5, CGFloat(ratio) * 116))
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 120, maxHeight: 120, alignment: .bottom)
                    .padding(.top, 6)
                    .overlay(Rectangle().fill(p.border).frame(height: 1), alignment: .bottom)

                    HStack {
                        Text("12a")
                        Spacer()
                        Text("6a")
                        Spacer()
                        Text("12p")
                        Spacer()
                        Text("6p")
                        Spacer()
                        Text("11p")
                    }
                    .font(.system(size: 11))
                    .foregroundColor(p.inkSoft)
                }
                .padding(16)
                .background(p.surface)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: p.shadowColor, radius: 10, x: 0, y: 4)

                // Discovered Species List
                Text("Discovered Species (\(lifelist.count))")
                    .font(SanctuaryFont.serif(19, weight: .bold))
                    .foregroundColor(p.ink)
                    .padding(.top, 2)

                if lifelist.isEmpty {
                    Text("Your discovered species will appear here as verified birds visit your feeder or sing into Song Catch.")
                        .font(.system(size: 13.5))
                        .foregroundColor(p.inkSoft)
                        .frame(maxWidth: .infinity)
                        .padding(28)
                        .background(p.surface)
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, style: StrokeStyle(lineWidth: 1, dash: [5, 5])))
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(lifelist) { entry in
                            lifeListRow(entry, palette: p)
                        }
                    }
                }
            }
            .padding(14)
        }
        .scrollDisabled(store.tourOpen)
        .sheet(item: $selectedSpeciesSighting) { item in
            SightingDetailSheet(sighting: item)
        }
    }

    private func bestSighting(for entry: LifeListEntry) -> Sighting? {
        let matching = store.effectiveSightings.filter {
            $0.isBird && $0.displaySpecies.caseInsensitiveCompare(entry.species) == .orderedSame
        }
        // Prefer latest photo capture (or highest confidence), else latest audio capture
        if let photo = matching.filter({ $0.mediaType == .photo && !$0.imagePath.isEmpty })
            .sorted(by: { $0.timestamp > $1.timestamp })
            .first {
            return photo
        }
        return matching.sorted(by: { $0.timestamp > $1.timestamp }).first
    }

    private func lifeListRow(_ entry: LifeListEntry, palette p: SanctuaryPalette) -> some View {
        let firstDate: String = {
            let f = DateFormatter()
            f.dateFormat = "MMM d"
            return f.string(from: Date(timeIntervalSince1970: entry.firstSeen))
        }()
        let playId = "ll-\(entry.species)"
        let isPlaying = audioService.playingSightingId == playId
        let hasAudio = (entry.latestLocalAudioFilename != nil) || (entry.latestAudioPath != nil)

        return HStack(spacing: 12) {
            if let bestImg = entry.bestImage, !bestImg.isEmpty {
                SightingPhotoView(imagePath: bestImg, hubURL: store.networkGuard.activeHubURL)
                    .frame(width: 66, height: 66)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                ZStack {
                    LinearGradient(colors: [p.brandDeep, p.accent.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "waveform")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.white)
                }
                .frame(width: 66, height: 66)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(entry.species)
                    .font(SanctuaryFont.serif(16.5, weight: .bold))
                    .foregroundColor(p.ink)

                Text("\(entry.visits) visit\(entry.visits == 1 ? "" : "s") • Peak \(Int((entry.bestConfidence * 100).rounded()))% • First \(firstDate)")
                    .font(.system(size: 12))
                    .foregroundColor(p.inkSoft)

                HStack(spacing: 6) {
                    if entry.seenCount > 0 {
                        Label("\(entry.seenCount) Seen", systemImage: "camera.fill")
                            .font(.system(size: 10.5, weight: .bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(p.surfaceAlt)
                            .foregroundColor(p.ink)
                            .clipShape(Capsule())
                    }
                    if entry.heardCount > 0 {
                        Label("\(entry.heardCount) Heard", systemImage: "waveform")
                            .font(.system(size: 10.5, weight: .bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(p.sageBg)
                            .foregroundColor(p.sageInk)
                            .clipShape(Capsule())
                    }
                }
            }

            Spacer()

            if hasAudio {
                Button {
                    audioService.togglePlayback(
                        sightingId: playId,
                        localFilename: entry.latestLocalAudioFilename,
                        remoteURL: entry.latestAudioPath.flatMap { store.resolvedAudioURL(for: $0) }
                    )
                } label: {
                    Image(systemName: isPlaying ? "stop.circle.fill" : "play.circle.fill")
                        .font(.system(size: 28))
                        .foregroundColor(p.accent)
                }
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 12.5, weight: .bold))
                .foregroundColor(p.inkSoft.opacity(0.7))
        }
        .padding(11)
        .background(p.surface)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: p.shadowColor, radius: 8, x: 0, y: 3)
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .onTapGesture {
            if let match = bestSighting(for: entry) {
                selectedSpeciesSighting = match
            }
        }
    }

    private struct AchievementItem {
        let icon: String
        let title: String
        let desc: String
        let unlocked: Bool
    }

    private func computeBadges(sightings: [Sighting], lifelist: [LifeListEntry]) -> [AchievementItem] {
        let hasCardinal = lifelist.contains { $0.species.lowercased().contains("cardinal") }
        let hasHighConf = sightings.contains { $0.classifierConfidence >= 0.92 }
        let hasEarly = sightings.contains { Calendar.current.component(.hour, from: Date(timeIntervalSince1970: $0.timestamp)) < 9 }
        let hasFav = sightings.contains(where: \.favorite)
        let hasSong = sightings.contains { $0.mediaType == .audio }

        return [
            AchievementItem(icon: "🌱", title: "First Visitor", desc: "Log 1 bird", unlocked: !sightings.isEmpty),
            AchievementItem(icon: "🦜", title: "3-Species", desc: "3 unique birds", unlocked: lifelist.count >= 3),
            AchievementItem(icon: "❤️", title: "Cardinal Club", desc: "Spot Cardinal", unlocked: hasCardinal),
            AchievementItem(icon: "🎯", title: "Sharp Focus", desc: "≥ 92% match", unlocked: hasHighConf),
            AchievementItem(icon: "🌅", title: "Dawn Chorus", desc: "Before 9 AM", unlocked: hasEarly),
            AchievementItem(icon: "🎵", title: "Song Catcher", desc: "Catch a song", unlocked: hasSong),
            AchievementItem(icon: "⭐", title: "Curator", desc: "Favorite 1", unlocked: hasFav)
        ]
    }
}
