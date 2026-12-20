import SwiftUI
import AuthenticationServices

/// Cross-Platform Account, Sign in with Apple & Google SSO Sheet (Shared between Web Prod & iPhone App)
struct AccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var auth: AuthManager
    @EnvironmentObject var store: AvianLensStore

    @State private var isSignUpMode = false
    @State private var displayName = ""
    @State private var email = ""
    @State private var password = ""
    #if DEV_APP
    @State private var showServerConfig = false
    #endif
    @State private var confirmDeleteAccount = false
    @State private var isDeletingAccount = false

    var body: some View {
        let p = theme.palette

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Header Hero
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: "person.crop.circle.badge.checkmark")
                                .font(.system(size: 24))
                                .foregroundColor(p.amber)
                            Text("AvianLens Account & SSO")
                                .font(SanctuaryFont.serif(20, weight: .bold))
                                .foregroundColor(.white)
                        }
                        Text("One account shared between your iPhone app and AvianLens Web Prod. Sign up with email or Google SSO — while physical feeder controls remain strictly on your local Wi-Fi.")
                            .font(.system(size: 12.5))
                            .foregroundColor(Color(hex: 0xB8CEC8))
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LinearGradient(colors: [p.brandDeep, p.brand], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    if let user = auth.currentUser {
                        // Signed-in Profile Card
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle().fill(p.accent)
                                    Text(String(user.displayName.prefix(1)).uppercased())
                                        .font(SanctuaryFont.serif(20, weight: .bold))
                                        .foregroundColor(.white)
                                }
                                .frame(width: 48, height: 48)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(user.displayName)
                                        .font(SanctuaryFont.serif(18, weight: .bold))
                                        .foregroundColor(p.ink)
                                    Text(user.email)
                                        .font(.system(size: 13))
                                        .foregroundColor(p.inkSoft)
                                }
                                Spacer()
                                Text(user.authProvider == "google" ? "Google SSO" : (user.authProvider == "apple" ? "Apple ID" : "Email"))
                                    .font(.system(size: 11, weight: .bold))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(p.sageBg)
                                    .foregroundColor(p.sageInk)
                                    .clipShape(Capsule())
                            }

                            Divider().overlay(p.border)

                            Text("Account Server: \(auth.accountServerURL) (\(auth.serverDatabaseEngine.uppercased()))")
                                .font(.system(size: 12))
                                .foregroundColor(p.inkSoft)

                            Button {
                                Task {
                                    await store.syncCloudAccountState()
                                    store.showToast("Synced preferences & Life List!")
                                }
                            } label: {
                                Label("Sync Preferences & Life List Now", systemImage: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(p.sageBg)
                                    .foregroundColor(p.sageInk)
                                    .clipShape(RoundedRectangle(cornerRadius: 11))
                            }

                            Button {
                                Task {
                                    await auth.signOut()
                                    store.cloudSyncedSightings = []
                                    store.showToast("Signed out.")
                                }
                            } label: {
                                Text("Sign Out")
                                    .font(.system(size: 14, weight: .bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(p.accent.opacity(0.14))
                                    .foregroundColor(p.accent)
                                    .clipShape(RoundedRectangle(cornerRadius: 11))
                            }

                            Button(role: .destructive) {
                                confirmDeleteAccount = true
                            } label: {
                                HStack(spacing: 6) {
                                    if isDeletingAccount {
                                        ProgressView().tint(.red)
                                    } else {
                                        Image(systemName: "trash.fill")
                                    }
                                    Text("Delete Account Permanently")
                                        .font(.system(size: 13.5, weight: .bold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Color.red.opacity(0.12))
                                .foregroundColor(.red)
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                            }
                            .disabled(isDeletingAccount)
                        }
                        .padding(16)
                        .background(p.surface)
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    } else {
                        // Sign-In / Sign-Up Card
                        VStack(alignment: .leading, spacing: 12) {
                            // Native Sign in with Apple Button
                            SignInWithAppleButton(.continue) { request in
                                request.requestedScopes = [.fullName, .email]
                            } onCompletion: { result in
                                Task {
                                    let ok = await auth.handleAppleSignIn(result: result)
                                    if ok {
                                        store.showToast("Signed in with Apple!")
                                        dismiss()
                                    }
                                }
                            }
                            .signInWithAppleButtonStyle(theme.isNightActive ? .white : .black)
                            .frame(height: 46)
                            .clipShape(RoundedRectangle(cornerRadius: 12))

                            // Google SSO Button (only shown when server reports google_enabled == true)
                            if auth.googleSSOAvailable {
                                Button {
                                    auth.signInWithGoogle()
                                } label: {
                                    HStack(spacing: 10) {
                                        Text("G")
                                            .font(.system(size: 17, weight: .black))
                                            .foregroundColor(Color(hex: 0x4285F4))
                                            .frame(width: 26, height: 26)
                                            .background(Color.white)
                                            .clipShape(Circle())
                                        Text("Continue with Google")
                                            .font(.system(size: 15, weight: .bold))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(p.surfaceAlt)
                                    .foregroundColor(p.ink)
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(p.border, lineWidth: 1.2))
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                                .disabled(auth.isLoading)
                            }

                            HStack {
                                Rectangle().fill(p.border).frame(height: 1)
                                Text("OR EMAIL").font(.system(size: 10.5, weight: .bold)).foregroundColor(p.inkSoft)
                                Rectangle().fill(p.border).frame(height: 1)
                            }

                            if let err = auth.errorMessage {
                                Text(err)
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundColor(p.accent)
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(p.accent.opacity(0.12))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }

                            if isSignUpMode {
                                TextField("Display Name", text: $displayName)
                                    .padding(11)
                                    .background(p.bg)
                                    .foregroundColor(p.ink)
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }

                            TextField("Email address", text: $email)
                                .keyboardType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(11)
                                .background(p.bg)
                                .foregroundColor(p.ink)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                            SecureField("Password (min 8 characters)", text: $password)
                                .padding(11)
                                .background(p.bg)
                                .foregroundColor(p.ink)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                            Button {
                                Task {
                                    let ok = isSignUpMode
                                        ? await auth.signUp(email: email, password: password, displayName: displayName)
                                        : await auth.signIn(email: email, password: password)
                                    if ok {
                                        store.showToast("Signed in as \(auth.currentUser?.displayName ?? email)!")
                                        dismiss()
                                    }
                                }
                            } label: {
                                HStack {
                                    if auth.isLoading { ProgressView().tint(.white) }
                                    Text(isSignUpMode ? "Create Account" : "Sign In")
                                        .font(.system(size: 15, weight: .bold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(p.accent)
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .disabled(auth.isLoading || email.isEmpty || password.isEmpty)

                            Button {
                                isSignUpMode.toggle()
                                auth.errorMessage = nil
                            } label: {
                                Text(isSignUpMode ? "Already have an account? Sign In" : "New to AvianLens? Create an Account")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(p.accent)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(16)
                        .background(p.surface)
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }

                    #if DEV_APP
                    // Optional Account Server Setting (AvianLensDev ONLY — hidden in Production)
                    DisclosureGroup("Account Server (Dev / Prod / Local)", isExpanded: $showServerConfig) {
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("https://avianlens-prod.onrender.com", text: $auth.accountServerURL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                                .padding(10)
                                .background(p.bg)
                                .foregroundColor(p.ink)
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                            HStack(spacing: 8) {
                                Button("Use AvianLens Cloud") {
                                    auth.accountServerURL = AuthManager.defaultProdAccountServer
                                    Task { await auth.fetchAuthConfig() }
                                }
                                .font(.system(size: 12, weight: .bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(p.surfaceAlt)
                                .foregroundColor(p.ink)
                                .clipShape(RoundedRectangle(cornerRadius: 8))

                                Button("Use Local Hub") {
                                    auth.accountServerURL = store.networkGuard.activeHubURL
                                    Task { await auth.fetchAuthConfig() }
                                }
                                .font(.system(size: 12, weight: .bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(p.surfaceAlt)
                                .foregroundColor(p.ink)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                        .padding(.top, 8)
                    }
                    .padding(14)
                    .background(p.surface)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .foregroundColor(p.ink)
                    #endif
                }
                .padding(16)
            }
            .background(p.bg.ignoresSafeArea())
            .navigationTitle("Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(p.accent)
                }
            }
            .task {
                await auth.fetchAuthConfig()
            }
            .alert("Delete Account Permanently?", isPresented: $confirmDeleteAccount) {
                Button("Cancel", role: .cancel) {}
                Button("Delete Permanently", role: .destructive) {
                    isDeletingAccount = true
                    Task {
                        let ok = await auth.deleteAccountPermanently()
                        isDeletingAccount = false
                        if ok {
                            store.cloudSyncedSightings = []
                            store.showToast("Account and cloud data permanently deleted.")
                            dismiss()
                        } else {
                            store.showToast(auth.errorMessage ?? "Could not delete account.")
                        }
                    }
                }
            } message: {
                Text("This permanently erases your AvianLens account, synced preferences, push tokens, and cloud Life List. This action cannot be undone.")
            }
        }
    }
}
