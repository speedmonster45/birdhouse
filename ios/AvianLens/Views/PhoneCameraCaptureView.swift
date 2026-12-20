import SwiftUI
import PhotosUI
import UIKit

/// Native iPhone Camera + Photo Library Bird Capture & Identification Sheet
struct PhoneCameraCaptureView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var store: AvianLensStore

    @State private var capturedImage: UIImage?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showingCamera = false
    @State private var isClassifying = false

    @State private var speciesName: String = ""
    @State private var confidence: Double = 0.0
    @State private var fieldNote: String = ""
    @State private var userNotes: String = ""
    @State private var locationLabel: String = "iPhone Camera"
    @State private var top3: [Top3Candidate] = []
    @State private var aiStatusMessage: String?

    @State private var showingSpeciesPicker = false
    @State private var speciesSearch = ""

    var body: some View {
        let p = theme.palette

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Photo Preview / Capture Area
                    ZStack {
                        if let img = capturedImage {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(height: 260)
                                .frame(maxWidth: .infinity)
                                .clipped()
                        } else {
                            VStack(spacing: 10) {
                                Image(systemName: "camera.viewfinder")
                                    .font(.system(size: 46))
                                    .foregroundColor(p.amber)
                                Text("Snap a Bird Photo")
                                    .font(SanctuaryFont.serif(19, weight: .bold))
                                    .foregroundColor(.white)
                                Text("Use your iPhone camera or choose a photo from your library to identify and add to your Life List.")
                                    .font(.system(size: 12.5))
                                    .foregroundColor(Color(hex: 0xB8CEC8))
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 18)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 230)
                            .background(LinearGradient(colors: [p.brandDeep, p.brand], startPoint: .topLeading, endPoint: .bottomTrailing))
                        }

                        if isClassifying {
                            Color.black.opacity(0.45)
                            VStack(spacing: 8) {
                                ProgressView().tint(.white).scaleEffect(1.2)
                                Text("Identifying bird species...")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(.white)
                            }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    // Camera & Library Action Buttons
                    HStack(spacing: 10) {
                        Button {
                            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                                showingCamera = true
                            } else {
                                aiStatusMessage = "Live camera is available on a physical iPhone. Pick a photo from your Library below!"
                            }
                        } label: {
                            Label("Take Photo", systemImage: "camera.fill")
                                .font(.system(size: 14, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(p.accent)
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Label("Photo Library", systemImage: "photo.on.rectangle")
                                .font(.system(size: 14, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(p.surfaceAlt)
                                .foregroundColor(p.ink)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }

                    if let status = aiStatusMessage {
                        Text(status)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(p.sageInk)
                            .padding(11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(p.sageBg)
                            .clipShape(RoundedRectangle(cornerRadius: 11))
                    }

                    if capturedImage != nil {
                        // Top-3 AI Candidates (if returned)
                        if !top3.isEmpty {
                            VStack(alignment: .leading, spacing: 7) {
                                Text("TOP-3 AI MATCH CANDIDATES")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundColor(p.inkSoft)

                                ForEach(top3) { cand in
                                    let isChosen = speciesName.caseInsensitiveCompare(cand.species) == .orderedSame
                                    Button {
                                        speciesName = cand.species
                                        confidence = cand.confidence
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
                            .padding(14)
                            .background(p.surface)
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.border, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }

                        // Species Details & Save Form
                        VStack(alignment: .leading, spacing: 11) {
                            HStack {
                                Text("Bird Species")
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundColor(p.inkSoft)
                                Spacer()
                                Button("Browse 964 Species") {
                                    showingSpeciesPicker = true
                                }
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(p.accent)
                            }

                            TextField("e.g. Unidentified Bird or species name", text: $speciesName)
                                .padding(10)
                                .background(p.bg)
                                .foregroundColor(p.ink)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                            TextField("Location (e.g. Back Deck, Trailhead)", text: $locationLabel)
                                .padding(10)
                                .background(p.bg)
                                .foregroundColor(p.ink)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                            TextField("Field journal note (optional)", text: $userNotes)
                                .padding(10)
                                .background(p.bg)
                                .foregroundColor(p.ink)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                            Button {
                                guard let img = capturedImage,
                                      let jpeg = img.jpegData(compressionQuality: 0.84) else { return }
                                Task {
                                    await store.savePhoneCameraBirdSighting(
                                        jpegData: jpeg,
                                        species: speciesName,
                                        confidence: confidence,
                                        fieldNote: fieldNote,
                                        userNotes: userNotes,
                                        locationLabel: locationLabel,
                                        top3: top3
                                    )
                                    store.selectedTab = .feed
                                    dismiss()
                                }
                            } label: {
                                Label("Save Bird Photo to Life List", systemImage: "checkmark.circle.fill")
                                    .font(.system(size: 15, weight: .bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                                    .background(p.accent)
                                    .foregroundColor(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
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
            .navigationTitle("Phone Bird Camera")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .foregroundColor(p.accent)
                }
            }
            .fullScreenCover(isPresented: $showingCamera) {
                NativeCameraPicker(image: $capturedImage)
                    .ignoresSafeArea()
            }
            .onChange(of: selectedPhotoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let uiImg = UIImage(data: data) {
                        capturedImage = uiImg
                    }
                }
            }
            .onChange(of: capturedImage) { _, newImage in
                guard let img = newImage else { return }
                Task { await runAutoIdentify(image: img) }
            }
            .sheet(isPresented: $showingSpeciesPicker) {
                speciesPickerSheet(palette: p)
            }
        }
    }

    private func runAutoIdentify(image: UIImage) async {
        guard let jpeg = image.jpegData(compressionQuality: 0.82) else { return }
        isClassifying = true
        aiStatusMessage = nil
        top3 = []
        fieldNote = ""
        defer { isClassifying = false }

        if let res = await store.classifyPhonePhotoOnServer(jpegData: jpeg, locationLabel: locationLabel) {
            speciesName = res.species
            confidence = res.confidence
            top3 = res.top3 ?? [Top3Candidate(species: res.species, confidence: res.confidence)]
            fieldNote = res.fieldNote ?? ""
            let pct = Int((res.confidence * 100).rounded())
            aiStatusMessage = "AI Vision identified: \(res.species) (\(pct)%). Tap Save or pick a different species below."
        } else {
            speciesName = "Unidentified Bird"
            confidence = 0.0
            top3 = []
            aiStatusMessage = "Offline mode — select a species from the 964-bird catalog below, or save as Unidentified Bird."
        }
    }

    private func speciesPickerSheet(palette p: SanctuaryPalette) -> some View {
        let q = speciesSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let list = q.isEmpty
            ? Array(BirdCatalog.shared.allSpeciesNames.prefix(80))
            : BirdCatalog.shared.allSpeciesNames.filter { $0.lowercased().contains(q) }.prefix(80).map { $0 }

        return NavigationStack {
            List(list, id: \.self) { name in
                Button(name) {
                    speciesName = name
                    confidence = max(confidence, 0.95)
                    showingSpeciesPicker = false
                }
                .foregroundColor(p.ink)
            }
            .searchable(text: $speciesSearch, prompt: "Search 964 bird species...")
            .navigationTitle("Pick Bird Species")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { showingSpeciesPicker = false }
                }
            }
        }
    }
}

struct NativeCameraPicker: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        picker.allowsEditing = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: NativeCameraPicker
        init(parent: NativeCameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage {
                parent.image = img
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
