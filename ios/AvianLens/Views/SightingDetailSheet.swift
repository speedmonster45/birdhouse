import SwiftUI

struct SightingDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var audioService: BirdAudioRecorderService
    @EnvironmentObject var store: AvianLensStore

    let sighting: Sighting

    @State private var editedSpecies: String = ""
    @State private var editedNotes: String = ""
    @State private var confirmDelete = false

    var body: some View {
        let p = theme.palette

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if sighting.mediaType == .audio {
                        audioPlayerBanner(palette: p)
                    } else {
                        SightingPhotoView(imagePath: sighting.imagePath, hubURL: store.networkGuard.activeHubURL)
                            .frame(height: 270)
                            .frame(maxWidth: .infinity)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(sighting.displaySpecies)
                                .font(SanctuaryFont.serif(24, weight: .bold))
                                .foregroundColor(p.ink)
                            Spacer()
                            Button {
                                Task { await store.toggleFavorite(for: sighting) }
                            } label: {
                                Image(systemName: sighting.favorite ? "heart.fill" : "heart")
                                    .font(.system(size: 18))
                                    .foregroundColor(sighting.favorite ? p.accent : p.inkSoft)
                            }
                        }

                        Text(metaSubtitle)
                            .font(.system(size: 12.5))
                            .foregroundColor(p.inkSoft)

                        if !sighting.fieldNote.isEmpty {
                            Text(sighting.fieldNote)
                                .font(.system(size: 14.5))
                                .foregroundColor(p.ink)
                                .padding(.top, 4)
                        }

                        if !sighting.plumageNotes.isEmpty {
                            Text("Notes: \(sighting.plumageNotes)")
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

                        ForEach(sighting.top3Candidates) { cand in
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

                    if sighting.isSample {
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
                                        await store.updateSighting(sighting, species: editedSpecies, userNotes: editedNotes)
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
                editedSpecies = sighting.displaySpecies
                editedNotes = sighting.userNotes
            }
            .confirmationDialog("Delete this sighting permanently?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete Permanently", role: .destructive) {
                    Task {
                        await store.deleteSighting(sighting)
                        dismiss()
                    }
                }
            }
        }
    }

    private var metaSubtitle: String {
        if sighting.mediaType == .audio {
            let loc = sighting.locationLabel.isEmpty ? "On the Go" : sighting.locationLabel
            return "\(sighting.formattedDate) • \(String(format: "%.1fs", max(1.0, sighting.audioDurationSec))) audio • \(loc)"
        }
        return "\(sighting.formattedDate) • \(sighting.distanceMm > 0 ? sighting.distanceMm : 220) mm focal zone"
    }

    private func audioPlayerBanner(palette p: SanctuaryPalette) -> some View {
        let isPlaying = audioService.playingSightingId == sighting.id
        return VStack(spacing: 14) {
            HStack {
                Label("Captured Bird Song", systemImage: "waveform")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Color(hex: 0x9BE8C5))
                Spacer()
                Text(String(format: "%.1f sec", max(1.0, sighting.audioDurationSec)))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white.opacity(0.85))
            }

            ProgressView(value: isPlaying ? audioService.playbackProgress : 0, total: 1.0)
                .tint(p.accent)

            Button {
                audioService.togglePlayback(
                    sightingId: sighting.id,
                    localFilename: sighting.localAudioFilename,
                    remoteURL: store.resolvedAudioURL(for: sighting.audioPath)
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
