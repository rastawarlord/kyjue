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
            if let message { Text(message).font(Appearance.base(.caption)).foregroundStyle(.red) }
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
    /// The username is remembered on this Mac only. The password is never stored.
    @AppStorage(KyjueSettingsKey.rememberMe) private var rememberMe = true
    @AppStorage(KyjueSettingsKey.lastUsername) private var lastUsername = ""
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
                .submitLabel(.go)
                .onSubmit { signIn() }
            Toggle("Remember me", isOn: $rememberMe)
                #if os(macOS)
                .toggleStyle(.checkbox)
                #endif
                .frame(maxWidth: .infinity, alignment: .leading)
                // Turning Remember me off forgets the saved username right away.
                .onChange(of: rememberMe) { _, enabled in
                    if !enabled { lastUsername = "" }
                }
            Button("Sign In") { signIn() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .frame(maxWidth: .infinity)
                .disabled(username.trimmed.isEmpty || secret.isEmpty)
            if let message { Text(message).font(Appearance.base(.caption)).foregroundStyle(.red) }
        }
        .onAppear {
            // Prefill the last successful username when Remember me was on.
            if rememberMe, username.isEmpty { username = lastUsername }
        }
    }

    private func signIn() {
        do {
            let user = try AuthService.signIn(username: username, secret: secret, context: modelContext)
            // Only a successful sign-in updates the remembered name.
            lastUsername = rememberMe ? user.username : ""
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
            AppLogo(size: 52)
            Text(title).font(Appearance.base(.title2).bold())
            Text(subtitle)
                .font(Appearance.base(.callout))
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

/// A restore waiting for passwords for the accounts it will create (see RestoreAccountsSheet).
struct AccountsRestorePrompt: Identifiable {
    let url: URL
    let accounts: [UserBackup]
    let keepNames: Bool
    var id: URL { url }
}

/// Shown during a restore for each account the backup holds that is not on this Mac. The backup has no passwords,
/// so the administrator doing the restore sets a new one for every account that will be created.
/// The length rule is the account role's (see AccountRole.minimumSecretLength), the same as for a new account.
struct RestoreAccountsSheet: View {
    let fileName: String
    let accounts: [UserBackup]
    let onRestore: ([String: String]) -> Void
    let onCancel: () -> Void

    @State private var entries: [String: PasswordEntry] = [:]

    private struct PasswordEntry {
        var secret = ""
        var confirmation = ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Create accounts from \(fileName)")
                .font(Appearance.base(.title2).bold())
            Text("These accounts are not on this Mac. The backup holds no passwords, so set a new password for each one. Each account keeps the role it had in the backup. Restore is available when every password is valid and both entries match.")
                .font(Appearance.base(.callout))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(accounts, id: \.username) { account in
                        accountFields(account)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Button("Cancel", role: .cancel) { onCancel() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Create Accounts and Restore") { onRestore(passwords) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!accounts.allSatisfy { isReady($0) })
            }
        }
        .padding(24)
        .frame(width: 480, height: 460)
    }

    private func accountFields(_ account: UserBackup) -> some View {
        let role = AccountRole(rawValue: account.role) ?? .user
        let entry = entries[account.username] ?? PasswordEntry()
        return VStack(alignment: .leading, spacing: 8) {
            Text("\(account.username) · \(account.displayName) · \(role.description)")
                .font(Appearance.base(.callout).bold())
            SecureField("New password (\(role.minimumSecretLength)+ characters)", text: binding(account.username, \.secret))
                .textContentType(.newPassword)
            SecureField("Confirm password", text: binding(account.username, \.confirmation))
                .textContentType(.newPassword)
            if !entry.secret.isEmpty, entry.secret.count < role.minimumSecretLength {
                Text("Use at least \(role.minimumSecretLength) characters.")
                    .font(Appearance.base(.caption)).foregroundStyle(.red)
            } else if !entry.confirmation.isEmpty, entry.secret != entry.confirmation {
                Text("The two entries do not match.")
                    .font(Appearance.base(.caption)).foregroundStyle(.red)
            }
        }
    }

    private func binding(_ username: String, _ key: WritableKeyPath<PasswordEntry, String>) -> Binding<String> {
        Binding(
            get: { entries[username]?[keyPath: key] ?? "" },
            set: { entries[username, default: PasswordEntry()][keyPath: key] = $0 }
        )
    }

    private func isReady(_ account: UserBackup) -> Bool {
        let role = AccountRole(rawValue: account.role) ?? .user
        let entry = entries[account.username] ?? PasswordEntry()
        return entry.secret.count >= role.minimumSecretLength && entry.secret == entry.confirmation
    }

    /// Passwords by username, for RestoreOptions.newAccountPasswords. Only called when every account is ready.
    private var passwords: [String: String] {
        Dictionary(uniqueKeysWithValues: accounts.map { ($0.username, entries[$0.username]?.secret ?? "") })
    }
}
