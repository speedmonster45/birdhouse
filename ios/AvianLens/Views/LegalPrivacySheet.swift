import SwiftUI

/// In-App Privacy, GDPR, Security & Legal Disclaimers Center.
/// Includes GDPR Art. 20 Data Export and Apple Guideline 5.1.1(v) / GDPR Art. 17 In-App Account Deletion.
struct LegalPrivacySheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var auth: AuthManager
    @EnvironmentObject var store: AvianLensStore

    @State private var confirmDeleteAccount = false
    @State private var isDeleting = false
    @State private var isExporting = false

    var body: some View {
        let p = theme.palette
        let base = auth.accountServerURL

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    sectionCard(
                        title: "Privacy & GDPR Compliance",
                        icon: "hand.raised.fill",
                        body: """
                        • Zero Third-Party Ad Tracking: AvianLens S3 never sells your data, serves no behavioral ads, and uses no cross-app tracking (no IDFA).
                        • Optional Account: Sign in with Apple, Google, or Email only if you want cross-device Life List sync.
                        • Bird Photos & Audio: Processed strictly to identify birds for your personal Life List. Photos are never shared to public showcases or social channels without explicit opt-in consent.
                        • Coarse Location: Optional on-device location labeling & biome detection; never sold or shared.
                        """,
                        palette: p
                    )

                    sectionCard(
                        title: "Security & Local-Only Feeder Isolation",
                        icon: "lock.shield.fill",
                        body: """
                        • Strict Home Wi-Fi Isolation: Physical smart bird feeder commands are restricted to authorized devices on your current local LAN — never accessible over the public internet by other users.
                        • Encrypted Storage & Transit: Session tokens are stored in iOS Keychain; all cloud traffic uses HTTPS/TLS; passwords are salted & hashed with PBKDF2-SHA256.
                        """,
                        palette: p
                    )

                    sectionCard(
                        title: "AI, Wildlife & Hardware Disclaimers",
                        icon: "exclamationmark.triangle.fill",
                        body: """
                        • AI Identification Estimate: Species IDs from photos and bird songs are automated probabilistic estimates for educational and recreational birdwatching. Always verify rare sightings with field guides.
                        • Wildlife Safety: Observe wild birds respectfully, keep feeders clean to prevent avian illness, and avoid disturbing nesting birds with audio playback.
                        • Optional DIY Hardware: Users building or operating optional solar ESP32-S3 feeders are responsible for safe lithium-ion battery handling and local radio compliance.
                        """,
                        palette: p
                    )

                    // Full Web Legal Links
                    VStack(alignment: .leading, spacing: 8) {
                        Text("FULL ONLINE POLICIES")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(p.inkSoft)

                        if let url = URL(string: "\(base)/privacy") {
                            Link("Privacy Policy & GDPR Notice →", destination: url)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(p.accent)
                        }
                        if let url = URL(string: "\(base)/terms") {
                            Link("Terms of Use & Legal Disclaimers →", destination: url)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(p.accent)
                        }
                        if let url = URL(string: "\(base)/support") {
                            Link("Support & Help Center →", destination: url)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(p.accent)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(p.surface)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    // GDPR Art. 20 Data Export & Art. 17 / Apple 5.1.1(v) Account Deletion
                    if auth.isSignedIn {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("YOUR DATA RIGHTS (GDPR & CCPA)")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(p.inkSoft)

                            Button {
                                isExporting = true
                                Task {
                                    if let json = await auth.exportAccountDataJSON() {
                                        UIPasteboard.general.string = json
                                        store.showToast("Exported account & Life List JSON to clipboard!")
                                    } else {
                                        store.showToast("Could not export right now — check internet connection.")
                                    }
                                    isExporting = false
                                }
                            } label: {
                                Label(isExporting ? "Exporting..." : "Export My Account & Life List (JSON)", systemImage: "square.and.arrow.up")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(p.surfaceAlt)
                                    .foregroundColor(p.ink)
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .disabled(isExporting)

                            Button(role: .destructive) {
                                confirmDeleteAccount = true
                            } label: {
                                Label(isDeleting ? "Deleting Account..." : "Permanently Delete Account & Synced Data", systemImage: "trash.fill")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Color.red.opacity(0.14))
                                    .foregroundColor(.red)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .disabled(isDeleting)
                        }
                        .padding(14)
                        .background(p.surface)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    Text("AvianLens S3 \(AppVersion.displayLabel) · © 2026 Nathan Gillespie")
                        .font(.system(size: 11.5))
                        .foregroundColor(p.inkSoft)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 4)
                }
                .padding(14)
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Privacy, Security & Legal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.bold)
                        .foregroundColor(p.accent)
                }
            }
            .confirmationDialog(
                "Permanently delete your AvianLens account, preferences, push tokens, and synced Life List? This cannot be undone.",
                isPresented: $confirmDeleteAccount,
                titleVisibility: .visible
            ) {
                Button("Delete Permanently", role: .destructive) {
                    isDeleting = true
                    Task {
                        let ok = await auth.deleteAccountPermanently()
                        isDeleting = false
                        if ok {
                            store.cloudSyncedSightings = []
                            store.showToast("Account and synced data permanently deleted.")
                            dismiss()
                        } else {
                            store.showToast("Account deletion failed — please try again online.")
                        }
                    }
                }
            }
        }
    }

    private func sectionCard(title: String, icon: String, body: String, palette p: SanctuaryPalette) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundColor(p.accent)
                Text(title)
                    .font(SanctuaryFont.serif(16, weight: .bold))
                    .foregroundColor(p.ink)
            }
            Text(body)
                .font(.system(size: 12.5))
                .foregroundColor(p.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(p.surface)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
