import SwiftUI

/// Dedicated On-the-Go Bird Song Catcher ("Song Catch")
/// Works 100% offline on hikes/walks via Apple SoundAnalysis + vDSP FFT acoustic matcher,
/// and upgrades with Gemini 2.5 Flash audio verification whenever connected to the home hub!
struct BirdSongCatcherView: View {
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var networkGuard: LocalNetworkGuard
    @EnvironmentObject var audioService: BirdAudioRecorderService
    @EnvironmentObject var store: AvianLensStore

    @State private var selectedSpecies: String = ""
    @State private var selectedConfidence: Double = 0.86
    @State private var vocalizationType: String = "Territorial Song"
    @State private var fieldNote: String = ""
    @State private var userNotes: String = ""
    @State private var locationLabel: String = "On the Go"
    @State private var speciesSearch: String = ""
    @State private var showingSpeciesPicker = false
    @State private var isRunningHubID = false
    @State private var hubCandidates: [Top3Candidate] = []
    @State private var attachedPhoto: UIImage?
    @State private var showingAttachCamera = false

    var body: some View {
        let p = theme.palette

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ParallaxScrollTracker()
                // Hero Recorder Studio Card
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Field Bird Song Catcher")
                                .font(SanctuaryFont.serif(21, weight: .bold))
                                .foregroundColor(.white)
                            Text("Record wild bird songs anywhere — works offline on the go and syncs to your Life List.")
                                .font(.system(size: 12.5))
                                .foregroundColor(Color(hex: 0xB8CEC8))
                        }
                        Spacer()
                        Image(systemName: "waveform.badge.mic")
                            .font(.system(size: 26))
                            .foregroundColor(p.amber)
                    }

                    // Live 32-Band FFT Spectrogram Visualizer
                    VStack(spacing: 8) {
                        HStack(alignment: .bottom, spacing: 3) {
                            ForEach(0..<audioService.spectrumBars.count, id: \.self) { idx in
                                let val = CGFloat(audioService.spectrumBars[idx])
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(
                                        LinearGradient(
                                            colors: [p.accent, p.amber, Color(hex: 0x7EE0B5)],
                                            startPoint: .bottom,
                                            endPoint: .top
                                        )
                                    )
                                    .frame(height: max(6, val * 92))
                                    .animation(.easeOut(duration: 0.08), value: val)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 96, maxHeight: 96, alignment: .bottom)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.28))
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                        HStack {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(audioService.liveBirdDetected ? Color(hex: 0x4ADE80) : (audioService.isRecording ? p.amber : Color.gray))
                                    .frame(width: 8, height: 8)
                                Text(audioService.liveBirdLabel)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Color(hex: 0xE6F2EE))
                                    .lineLimit(1)
                            }
                            Spacer()
                            if audioService.peakFrequencyHz > 200 {
                                Text("\(Int(audioService.peakFrequencyHz)) Hz")
                                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.white.opacity(0.14))
                                    .foregroundColor(p.amber)
                                    .clipShape(Capsule())
                            }
                        }
                    }

                    // Record / Stop Primary Action Button
                    HStack(spacing: 12) {
                        Button {
                            if audioService.isRecording {
                                audioService.stopRecording()
                                populateFromLatestRecording()
                            } else {
                                hubCandidates = []
                                audioService.startRecording()
                            }
                        } label: {
                            HStack(spacing: 9) {
                                Image(systemName: audioService.isRecording ? "stop.fill" : "record.circle")
                                    .font(.system(size: 18, weight: .bold))
                                Text(audioService.isRecording
                                     ? "Stop Listening (\(String(format: "%.1fs", audioService.elapsedSeconds)))"
                                     : "Tap to Catch Bird Song")
                                    .font(.system(size: 15, weight: .bold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(audioService.isRecording ? Color(hex: 0xC9341E) : p.accent)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 13))
                            .shadow(color: p.accent.opacity(0.45), radius: 10, x: 0, y: 4)
                        }
                    }

                    if let err = audioService.errorMessage {
                        Text(err)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Color(hex: 0xFCD34D))
                    }
                }
                .padding(16)
                .background(LinearGradient(colors: [p.brandDeep, p.brand], startPoint: .topLeading, endPoint: .bottomTrailing))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: p.shadowColor, radius: 14, x: 0, y: 6)
                .tourTarget(.songCatcher)

                // Captured Recording Review & Add to Life List Panel
                if let rec = audioService.latestRecording {
                    capturedReviewCard(rec, palette: p)
                }

                if store.flags.devBirdSchedules {
                    BirdScheduleCardView()
                }

                // Built-in Songbird Acoustic Field Guide Quick Reference
                VStack(alignment: .leading, spacing: 10) {
                    Text("Backyard & Trail Song Guide")
                        .font(SanctuaryFont.serif(18, weight: .bold))
                        .foregroundColor(p.ink)
                    Text("Built-in offline acoustic signatures for instant field matching even with zero cell service.")
                        .font(.system(size: 12.5))
                        .foregroundColor(p.inkSoft)

                    ForEach(BirdCatalog.shared.acousticProfiles.prefix(6)) { bird in
                        HStack(alignment: .top, spacing: 10) {
                            Circle()
                                .fill(Color(hex: bird.accentHex))
                                .frame(width: 10, height: 10)
                                .padding(.top, 5)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(bird.commonName)
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(p.ink)
                                    Spacer()
                                    Text("\(Int(bird.peakFreqLowHz))–\(Int(bird.peakFreqHighHz)) Hz")
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .foregroundColor(p.inkSoft)
                                }
                                Text(bird.cadenceDescription)
                                    .font(.system(size: 12.5))
                                    .foregroundColor(p.inkSoft)
                            }
                        }
                        .padding(11)
                        .background(p.surfaceAlt)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(16)
                .background(p.surface)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
            .padding(14)
        }
        .scrollDisabled(store.tourOpen)
        .sheet(isPresented: $showingSpeciesPicker) {
            speciesDirectorySheet(palette: p)
        }
        .fullScreenCover(isPresented: $showingAttachCamera) {
            NativeCameraPicker(image: $attachedPhoto)
                .ignoresSafeArea()
        }
        .onChange(of: audioService.latestRecording?.localFilename) { _, _ in
            if audioService.latestRecording != nil {
                populateFromLatestRecording()
            }
        }
        .onAppear {
            if audioService.latestRecording != nil && selectedSpecies.isEmpty {
                populateFromLatestRecording()
            }
        }
    }

    private func populateFromLatestRecording() {
        guard let rec = audioService.latestRecording else { return }
        if let top = rec.offlineCandidates.first {
            selectedSpecies = top.species
            selectedConfidence = top.confidence
            if let profile = BirdCatalog.shared.profile(for: top.species) {
                vocalizationType = profile.vocalizationType
                fieldNote = profile.fieldNote
            } else {
                vocalizationType = "Field Recording"
                fieldNote = "Captured on the go (\(Int(rec.dominantFreqHz)) Hz peak frequency)."
            }
        }
    }

    private func capturedReviewCard(_ rec: CapturedBirdRecording, palette p: SanctuaryPalette) -> some View {
        let isPlaying = audioService.playingSightingId == "preview-capture"
        let displayCandidates = hubCandidates.isEmpty ? rec.offlineCandidates : hubCandidates

        return VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text("Song Captured • \(String(format: "%.1fs", rec.durationSec))")
                    .font(SanctuaryFont.serif(18, weight: .bold))
                    .foregroundColor(p.ink)
                Spacer()
                Button {
                    audioService.togglePlayback(sightingId: "preview-capture", localFilename: rec.localFilename, remoteURL: nil)
                } label: {
                    Label(isPlaying ? "Stop" : "Play Clip", systemImage: isPlaying ? "stop.fill" : "play.fill")
                        .font(.system(size: 12.5, weight: .bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(p.sageBg)
                        .foregroundColor(p.sageInk)
                        .clipShape(Capsule())
                }
            }

            HStack(spacing: 8) {
                Text("Peak \(Int(rec.dominantFreqHz)) Hz")
                    .font(.system(size: 11.5, weight: .bold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(p.surfaceAlt)
                    .foregroundColor(p.ink)
                    .clipShape(Capsule())

                Text(rec.tonality >= 0.68 ? "Pure Whistle" : (rec.tonality >= 0.45 ? "Warble / Trill" : "Harsh / Broadband"))
                    .font(.system(size: 11.5, weight: .bold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(p.surfaceAlt)
                    .foregroundColor(p.inkSoft)
                    .clipShape(Capsule())

                if rec.soundAnalysisBirdConfidence > 0 {
                    Text("Bird: \(Int(rec.soundAnalysisBirdConfidence * 100))%")
                        .font(.system(size: 11.5, weight: .bold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(p.sageBg)
                        .foregroundColor(p.sageInk)
                        .clipShape(Capsule())
                }
            }

            // Suggested Acoustic Candidates
            VStack(alignment: .leading, spacing: 6) {
                Text(hubCandidates.isEmpty
                     ? "OFFLINE ACOUSTIC HINTS (PICK OR VERIFY WITH HUB AI)"
                     : "HUB AI AUDIO MATCHES (TAP TO SELECT)")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(p.inkSoft)

                ForEach(displayCandidates) { cand in
                    let isChosen = selectedSpecies.caseInsensitiveCompare(cand.species) == .orderedSame
                    Button {
                        selectedSpecies = cand.species
                        selectedConfidence = cand.confidence
                        if let prof = BirdCatalog.shared.profile(for: cand.species) {
                            vocalizationType = prof.vocalizationType
                            fieldNote = prof.fieldNote
                        }
                    } label: {
                        HStack {
                            Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(isChosen ? p.accent : p.inkSoft)
                            Text(cand.species)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(p.ink)
                            Spacer()
                            Text("\(Int((cand.confidence * 100).rounded()))%")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(isChosen ? p.accent : p.inkSoft)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(isChosen ? p.accent.opacity(0.12) : p.surfaceAlt)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(isChosen ? p.accent : p.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }

            HStack(spacing: 8) {
                Button {
                    showingSpeciesPicker = true
                } label: {
                    Label("Pick from 964 Species", systemImage: "list.bullet")
                        .font(.system(size: 12.5, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(p.surfaceAlt)
                        .foregroundColor(p.ink)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                if store.hubConnected {
                    Button {
                        isRunningHubID = true
                        Task {
                            if let ai = await store.identifyCapturedAudioWithHub(rec) {
                                hubCandidates = ai.top3
                                selectedSpecies = ai.species
                                selectedConfidence = ai.confidence
                                vocalizationType = ai.vocalizationType
                                fieldNote = ai.fieldNote
                            }
                            isRunningHubID = false
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if isRunningHubID { ProgressView().scaleEffect(0.75) }
                            Text(isRunningHubID ? "Analyzing..." : "✨ Hub AI Check")
                        }
                        .font(.system(size: 12.5, weight: .bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(p.sageBg)
                        .foregroundColor(p.sageInk)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .disabled(isRunningHubID)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                TextField("Species Name", text: $selectedSpecies)
                    .padding(10)
                    .background(p.bg)
                    .foregroundColor(p.ink)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                TextField("Location (e.g. Oak Trail, City Park)", text: $locationLabel)
                    .padding(10)
                    .background(p.bg)
                    .foregroundColor(p.ink)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                TextField("Field journal notes (optional)", text: $userNotes)
                    .padding(10)
                    .background(p.bg)
                    .foregroundColor(p.ink)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            // Optional Phone Camera Photo Attachment for this Bird Song
            if let photo = attachedPhoto {
                HStack(spacing: 10) {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    Text("Photo attached to this song catch")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(p.ink)
                    Spacer()
                    Button("Remove") { attachedPhoto = nil }
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(p.accent)
                }
                .padding(8)
                .background(p.surfaceAlt)
                .clipShape(RoundedRectangle(cornerRadius: 11))
            } else if store.flags.phoneCameraCapture {
                Button {
                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        showingAttachCamera = true
                    } else {
                        store.isPhoneCameraOpen = true
                    }
                } label: {
                    Label("Snap Optional Photo of This Bird", systemImage: "camera.fill")
                        .font(.system(size: 12.5, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(p.surfaceAlt)
                        .foregroundColor(p.ink)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }

            HStack(spacing: 10) {
                Button {
                    let jpeg = attachedPhoto?.jpegData(compressionQuality: 0.82)
                    Task {
                        await store.saveBirdSongToLifeList(
                            recording: rec,
                            species: selectedSpecies,
                            confidence: selectedConfidence,
                            vocalizationType: vocalizationType,
                            fieldNote: fieldNote,
                            userNotes: userNotes,
                            locationLabel: locationLabel,
                            top3: displayCandidates,
                            attachedPhotoData: jpeg
                        )
                        audioService.latestRecording = nil
                        attachedPhoto = nil
                        userNotes = ""
                        store.selectedTab = .lifelist
                    }
                } label: {
                    Label("Add Song to Life List", systemImage: "plus.circle.fill")
                        .font(.system(size: 14.5, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(p.accent)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                Button("Discard") {
                    audioService.discardLatestRecording()
                }
                .font(.system(size: 13.5, weight: .bold))
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(p.accent.opacity(0.14))
                .foregroundColor(p.accent)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(16)
        .background(p.surface)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.accent, lineWidth: 1.5))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: p.shadowColor, radius: 12, x: 0, y: 5)
    }

    private func speciesDirectorySheet(palette p: SanctuaryPalette) -> some View {
        let query = speciesSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matches = query.isEmpty
            ? Array(BirdCatalog.shared.allSpeciesNames.prefix(80))
            : BirdCatalog.shared.allSpeciesNames.filter { $0.lowercased().contains(query) }.prefix(80).map { $0 }

        return NavigationStack {
            List(matches, id: \.self) { name in
                Button {
                    selectedSpecies = name
                    selectedConfidence = 0.90
                    if let prof = BirdCatalog.shared.profile(for: name) {
                        vocalizationType = prof.vocalizationType
                        fieldNote = prof.fieldNote
                    }
                    showingSpeciesPicker = false
                } label: {
                    HStack {
                        Text(name).foregroundColor(p.ink)
                        Spacer()
                        if BirdCatalog.shared.profile(for: name) != nil {
                            Text("Song Profile")
                                .font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(p.sageBg)
                                .foregroundColor(p.sageInk)
                                .clipShape(Capsule())
                        }
                    }
                }
            }
            .searchable(text: $speciesSearch, prompt: "Search 964 bird species...")
            .navigationTitle("Select Bird Species")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { showingSpeciesPicker = false }
                }
            }
        }
    }
}
