import SwiftUI

struct SightingDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var audioService: BirdAudioRecorderService
    @EnvironmentObject var flags: FeatureFlagStore
    @EnvironmentObject var store: AvianLensStore

    let sighting: Sighting

    private var liveSighting: Sighting {
        store.effectiveSightings.first(where: { $0.id == sighting.id }) ?? sighting
    }

    @State private var editedSpecies: String = ""
    @State private var editedNotes: String = ""
    @State private var confirmDelete = false
    @State private var checkedMarks: Set<Int> = []

    var body: some View {
        let p = theme.palette
        let current = liveSighting

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if current.mediaType == .audio {
                        audioPlayerBanner(for: current, palette: p)
                        if !current.imagePath.isEmpty {
                            SightingPhotoView(imagePath: current.imagePath, hubURL: store.networkGuard.activeHubURL)
                                .frame(height: 220)
                                .frame(maxWidth: .infinity)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                    } else {
                        SightingPhotoView(imagePath: current.imagePath, hubURL: store.networkGuard.activeHubURL)
                            .frame(height: 270)
                            .frame(maxWidth: .infinity)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(current.displaySpecies)
                                .font(SanctuaryFont.serif(24, weight: .bold))
                                .foregroundColor(p.ink)
                            Spacer()
                            Button {
                                Task { await store.toggleFavorite(for: current) }
                            } label: {
                                Image(systemName: current.favorite ? "heart.fill" : "heart")
                                    .font(.system(size: 18))
                                    .foregroundColor(current.favorite ? p.accent : p.inkSoft)
                            }
                        }

                        Text(metaSubtitle(for: current))
                            .font(.system(size: 12.5))
                            .foregroundColor(p.inkSoft)

                        if !current.fieldNote.isEmpty {
                            Text(current.fieldNote)
                                .font(.system(size: 14.5))
                                .foregroundColor(p.ink)
                                .padding(.top, 4)
                        }

                        if !current.plumageNotes.isEmpty {
                            Text("Notes: \(current.plumageNotes)")
                                .font(.system(size: 13))
                                .foregroundColor(p.inkSoft)
                                .padding(.top, 2)
                        }
                    }

                    // Top-3 AI Confidence Bars
                    VStack(alignment: .leading, spacing: 8) {
                        Text("TOP-3 AI MATCH SCORES")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(0.5)
                            .foregroundColor(p.inkSoft)

                        ForEach(current.top3Candidates) { cand in
                            let pct = Int((cand.confidence * 100).rounded())
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(cand.species)
                                        .font(.system(size: 13.5, weight: .medium))
                                        .foregroundColor(p.ink)
                                    Spacer()
                                    Text("\(pct)%")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(p.ink)
                                }
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(p.surfaceAlt)
                                        Capsule()
                                            .fill(p.accent)
                                            .frame(width: max(8, geo.size.width * CGFloat(min(1, max(0, cand.confidence)))))
                                    }
                                }
                                .frame(height: 8)
                            }
                        }
                    }
                    .padding(14)
                    .background(p.surface)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    if flags.devSpeciesCompare {
                        devSpeciesCompareCard(for: current, palette: p)
                    }

                    if current.isSample {
                        Text("Sample preview card — stays visible until your first real bird photo or bird song is saved.")
                            .font(.system(size: 12.5))
                            .foregroundColor(p.inkSoft)
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Correct Species Name")
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundColor(p.inkSoft)
                                TextField("Species name", text: $editedSpecies)
                                    .padding(10)
                                    .background(p.bg)
                                    .foregroundColor(p.ink)
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }

                            VStack(alignment: .leading, spacing: 5) {
                                Text("Personal Field Journal Note")
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundColor(p.inkSoft)
                                TextField("e.g., Singing from oak branch after sunrise", text: $editedNotes)
                                    .padding(10)
                                    .background(p.bg)
                                    .foregroundColor(p.ink)
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }

                            HStack(spacing: 10) {
                                Button {
                                    Task {
                                        await store.updateSighting(current, species: editedSpecies, userNotes: editedNotes)
                                        dismiss()
                                    }
                                } label: {
                                    Text("Save Changes")
                                        .font(.system(size: 14, weight: .bold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 11)
                                        .background(p.accent)
                                        .foregroundColor(.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 11))
                                }

                                Button(role: .destructive) {
                                    confirmDelete = true
                                } label: {
                                    Text("Delete")
                                        .font(.system(size: 14, weight: .bold))
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 11)
                                        .background(p.accent.opacity(0.14))
                                        .foregroundColor(p.accent)
                                        .clipShape(RoundedRectangle(cornerRadius: 11))
                                }
                            }
                        }
                        .padding(14)
                        .background(p.surface)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
                .padding(16)
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Sighting Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .foregroundColor(p.accent)
                }
            }
            .onAppear {
                editedSpecies = current.displaySpecies
                editedNotes = current.userNotes
                if flags.devSpeciesCompare {
                    flags.trackEvent(experiment: "compare_layout", eventName: "drawer_viewed")
                }
            }
            .confirmationDialog("Delete this sighting permanently?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete Permanently", role: .destructive) {
                    Task {
                        await store.deleteSighting(current)
                        dismiss()
                    }
                }
            }
        }
    }

    private func metaSubtitle(for current: Sighting) -> String {
        if current.mediaType == .audio {
            let loc = current.locationLabel.isEmpty ? "On the Go" : current.locationLabel
            return "\(current.formattedDate) • \(String(format: "%.1fs", max(1.0, current.audioDurationSec))) audio • \(loc)"
        }
        return "\(current.formattedDate) • \(current.distanceMm > 0 ? current.distanceMm : 220) mm focal zone"
    }

    private func devSpeciesCompareCard(for current: Sighting, palette p: SanctuaryPalette) -> some View {
        let info = DevFieldGuideHelper.compareInfo(for: current.displaySpecies)
        let variant = flags.variant(for: "compare_layout")
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(variant == "A" ? "🔎 Look-Alike Guide" : "✅ Field-Mark Verification")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(p.ink)
                Spacer()
                if flags.isDevOrBetaBuild {
                    Text("DEV A/B · VAR \(variant)")
                        .font(.system(size: 9.5, weight: .black))
                        .foregroundColor(p.accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(p.accent.opacity(0.14))
                        .clipShape(Capsule())
                }
            }

            Text("Compare vs. \(info.lookAlike)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(p.inkSoft)

            if variant == "A" {
                Text(info.tip)
                    .font(.system(size: 13))
                    .foregroundColor(p.ink)
            } else {
                VStack(spacing: 6) {
                    ForEach(Array(info.marks.enumerated()), id: \.offset) { idx, mark in
                        let checked = checkedMarks.contains(idx)
                        Button {
                            if checked {
                                checkedMarks.remove(idx)
                            } else {
                                checkedMarks.insert(idx)
                                flags.trackEvent(experiment: "compare_layout", eventName: "mark_checked_\(idx)")
                            }
                        } label: {
                            HStack(spacing: 9) {
                                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(checked ? Color(hex: 0x25A168) : p.inkSoft)
                                Text(mark)
                                    .font(.system(size: 13))
                                    .foregroundColor(p.ink)
                                    .multilineTextAlignment(.leading)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(checked ? Color(hex: 0x25A168, alpha: 0.12) : p.bg)
                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(checked ? Color(hex: 0x25A168) : p.border, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                        }
                    }
                    HStack {
                        Spacer()
                        Text("\(checkedMarks.count) / \(info.marks.count) field marks verified")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(checkedMarks.count == info.marks.count ? Color(hex: 0x25A168) : p.inkSoft)
                    }
                }
            }
        }
        .padding(14)
        .background(p.surface)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func audioPlayerBanner(for current: Sighting, palette p: SanctuaryPalette) -> some View {
        let isPlaying = audioService.playingSightingId == current.id
        return VStack(spacing: 14) {
            HStack {
                Label("Captured Bird Song", systemImage: "waveform")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Color(hex: 0x9BE8C5))
                Spacer()
                Text(String(format: "%.1f sec", max(1.0, current.audioDurationSec)))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white.opacity(0.85))
            }

            ProgressView(value: isPlaying ? audioService.playbackProgress : 0, total: 1.0)
                .tint(p.accent)

            Button {
                audioService.togglePlayback(
                    sightingId: current.id,
                    localFilename: current.localAudioFilename,
                    remoteURL: store.resolvedAudioURL(for: current.audioPath)
                )
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: isPlaying ? "stop.circle.fill" : "play.circle.fill")
                        .font(.system(size: 20))
                    Text(isPlaying ? "Stop Playback" : "Listen to Recording")
                        .font(.system(size: 14, weight: .bold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(p.accent)
                .foregroundColor(.white)
                .clipShape(RoundedRectangle(cornerRadius: 11))
            }
        }
        .padding(16)
        .background(LinearGradient(colors: [p.brandDeep, p.brand], startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}
