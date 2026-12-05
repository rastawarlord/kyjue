import SwiftUI
import SwiftData

/// Shown before anything else when no account exists yet. Creates the first Administrator.
struct FirstRunView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var username = ""
    @State private var displayName = ""
    @State private var secret = ""
    @State private var confirmation = ""
    @State private var message: String?

    var body: some View {
        AuthCard(title: "Set up Kyjue", subtitle: "Create the Administrator account. It manages users and AI agents.") {
            TextField("Username", text: $username)
                .textContentType(.username)
            TextField("Display name", text: $displayName)
            SecureField("Password (8+ characters)", text: $secret)
                .textContentType(.newPassword)
            SecureField("Confirm password", text: $confirmation)
                .textContentType(.newPassword)
            Button("Create Administrator") { create() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .frame(maxWidth: .infinity)
            if let message { Text(message).font(.caption).foregroundStyle(.red) }
        }
    }

    private func create() {
        do {
            _ = try AuthService.createAccount(
                username: username, displayName: displayName, role: .administrator,
                secret: secret, confirmation: confirmation, by: nil, context: modelContext
            )
            try modelContext.save()
            // Sign the new administrator in straight away.
            let user = try AuthService.signIn(username: username, secret: secret, context: modelContext)
            AuthSession.shared.begin(user)
        } catch {
            message = error.localizedDescription
        }
    }
}

/// Username and password (or agent token) sign-in.
struct LoginView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var username = ""
    @State private var secret = ""
    @State private var message: String?

    var body: some View {
        AuthCard(title: "Sign in to Kyjue", subtitle: "Administrators, users, and AI agents sign in here. Agents use their access token as the password.") {
            TextField("Username", text: $username)
                .textContentType(.username)
                .onSubmit { signIn() }
            SecureField("Password or access token", text: $secret)
                .textContentType(.password)
                .onSubmit { signIn() }
            Button("Sign In") { signIn() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .frame(maxWidth: .infinity)
                .disabled(username.trimmed.isEmpty || secret.isEmpty)
            if let message { Text(message).font(.caption).foregroundStyle(.red) }
        }
    }

    private func signIn() {
        do {
            let user = try AuthService.signIn(username: username, secret: secret, context: modelContext)
            AuthSession.shared.begin(user)
            secret = ""
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }
}

/// Centered card used by the sign-in screens.
struct AuthCard<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 16) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(KyjuePalette.blue.gradient)
                .frame(width: 52, height: 52)
                .overlay { Text("K").font(.title.bold()).foregroundStyle(.white) }
            Text(title).font(.title2.bold())
            Text(subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            VStack(spacing: 10) { content }
                .textFieldStyle(.roundedBorder)
                .frame(width: 320)
        }
        .padding(40)
        .frame(minWidth: 480, minHeight: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.appGroupedBackground)
    }
}
