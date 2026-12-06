import SwiftUI
import OSLog
import SwiftData

/// Settings window (Kyjue > Settings…, ⌘,, or the gear button in any window).
struct KyjueMacSettings: View {
    @Query(sort: \AppUser.username) private var users: [AppUser]
    @Query(sort: \Project.name) private var projects: [Project]
    @AppStorage("kyjue.selectedProjectID") private var selectedProjectID = ""
    @State private var session = AuthSession.shared
    @State private var showingNewAccount = false
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openWindow) private var openWindow

    private var actor: AppUser? { session.current }

    var body: some View {
        TabView {
            generalTab
                .tabItem { Label("General", systemImage: "gearshape") }
            workflowTab
                .tabItem { Label("Workflow", systemImage: "arrow.triangle.branch") }
            BoardSettingsView()
                .tabItem { Label("Board", systemImage: "rectangle.split.3x1") }
            AppearanceSettingsView()
                .tabItem { Label("Appearance", systemImage: "paintpalette") }
            if actor?.role == .administrator {
                administratorTab
                    .tabItem { Label("Administrator", systemImage: "wrench.and.screwdriver") }
            }
            accountTab
                .tabItem { Label("Account", systemImage: "person.crop.circle") }
            if actor?.role.canManageAccounts == true {
                usersTab
                    .tabItem { Label("Users", systemImage: "person.2") }
            }
        }
        .frame(width: 600, height: 560)
        .sheet(isPresented: $showingNewAccount) {
            NewAccountSheet(actor: actor)
        }
    }

    private var generalTab: some View {
        Form {
            Section("Appearance") {
                if let actor {
                    Toggle("Animate the Kyjue logo", isOn: Binding(
                        get: { actor.logoAnimationEnabled },
                        set: { newValue in
                            actor.logoAnimationEnabled = newValue
                            do {
                                try modelContext.save()
                            } catch {
                                Logger(subsystem: "org.kyjue", category: "settings")
                                    .error("Saving the logo setting failed: \(error.localizedDescription, privacy: .public)")
                            }
                        }
                    ))
                    Text("The K in the top-left corner flickers like a flame. This setting is saved to your account and applies at every sign-in.")
                        .font(Appearance.base(.caption))
                        .foregroundStyle(.secondary)
                } else {
                    Text("Sign in to change this setting.")
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                if let actor {
                    LabeledContent("Card title size") {
                        HStack {
                            Slider(value: Binding(
                                get: { actor.cardTitleSize },
                                set: { newValue in
                                    actor.cardTitleSize = HomeTitleStyle.clampedSize(newValue.rounded())
                                    saveWorkflowChange()
                                }
                            ), in: HomeTitleStyle.sizeRange, step: 1)
                                .frame(width: 180)
                            Text("\(Int(actor.cardTitleSize)) pt")
                                .monospacedDigit()
                                .frame(width: 48, alignment: .trailing)
                        }
                    }
                    Text("Every card title on Home uses this size. Body text is smaller. This is saved to your account.")
                        .font(Appearance.base(.caption))
                        .foregroundStyle(.secondary)
                } else {
                    Text("Sign in to change this setting.")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Home")
            }
            Section {
                if let actor {
                    Toggle("Show OBE and Canceled items on the Timeline", isOn: Binding(
                        get: { actor.showOBEAndCanceledOnTimeline == true },
                        set: { newValue in
                            actor.showOBEAndCanceledOnTimeline = newValue
                            saveWorkflowChange()
                        }
                    ))
                    Text("You are asked once on first use of the Timeline. When on, OBE and Canceled items show for the current sprint, dashed like the board. This is saved to your account.")
                        .font(Appearance.base(.caption))
                        .foregroundStyle(.secondary)
                } else {
                    Text("Sign in to change this setting.")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Timeline")
            }
            AboutSettingsSection()
        }
        .formStyle(.grouped)
    }

    /// Opens the Administrator window: backups, dumps, logs, crash reports, and project changes.
    private var administratorTab: some View {
        Form {
            Section {
                Button("Open Administrator Window", systemImage: "macwindow") {
                    openWindow(id: AdministratorWindow.id)
                }
            } header: {
                Text("Administrator")
            } footer: {
                Text("The Administrator window opens beside the app. Move it or snap it to the side of the screen as you like.")
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
    }

    /// Per-project workflow options. Applies to the project selected in the main window.
    private var workflowTab: some View {
        Form {
            Section("Change Requests") {
                if let project = workflowProject {
                    Toggle("Require approval before Done", isOn: Binding(
                        get: { project.requiresChangeRequestApproval },
                        set: { newValue in
                            project.requiresChangeRequestApproval = newValue
                            saveWorkflowChange()
                        }
                    ))
                    Text("Project: \(project.name). When on, a Change Request needs an approver, and that person must record approval before it can move to Done.")
                        .font(Appearance.base(.caption))
                        .foregroundStyle(.secondary)
                } else {
                    Text("Create a project first.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var workflowProject: Project? {
        projects.first { $0.id.uuidString == selectedProjectID } ?? projects.first
    }

    private func saveWorkflowChange() {
        do {
            try modelContext.save()
        } catch {
            Logger(subsystem: "org.kyjue", category: "settings").error("Could not save workflow setting: \(error.localizedDescription)")
        }
    }

    private var accountTab: some View {
        Form {
            if let actor {
                Section("Signed in") {
                    LabeledContent("Name", value: actor.displayName)
                    LabeledContent("Username", value: actor.username)
                    LabeledContent("Role", value: actor.role.description)
                }
                Section {
                    Button("Sign Out", role: .destructive) { session.signOut() }
                }
            } else {
                Text("Not signed in.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var usersTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Accounts")
                    .font(Appearance.base(.headline).bold())
                Spacer()
                Button("Add Account…", systemImage: "person.badge.plus") { showingNewAccount = true }
            }
            List(users) { user in
                UserRow(user: user, actor: actor)
            }
            Text("Administrators manage accounts. Users work on items. AI agents sign in with an access token.")
                .font(Appearance.base(.caption))
                .foregroundStyle(.secondary)
        }
        .padding(16)
    }
}

/// One account in the Users list. Administrators can disable or re-enable accounts.
private struct UserRow: View {
    @Environment(\.modelContext) private var modelContext
    let user: AppUser
    let actor: AppUser?
    @State private var message: String?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(user.isActive ? Appearance.accent : .secondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(user.displayName).font(Appearance.base(.body))
                Text("\(user.username) · \(user.role.description)")
                    .font(Appearance.base(.caption))
                    .foregroundStyle(.secondary)
                if let message { Text(message).font(Appearance.base(.caption)).foregroundStyle(.red) }
            }
            Spacer()
            Toggle("Active", isOn: Binding(
                get: { user.isActive },
                set: { newValue in
                    guard let actor else { return }
                    do {
                        try AuthService.setActive(user, newValue, by: actor)
                        try modelContext.save()
                        message = nil
                    } catch {
                        message = error.localizedDescription
                    }
                }
            ))
            .labelsHidden()
            .disabled(user.id == actor?.id)
        }
    }

    private var icon: String {
        switch user.role {
        case .administrator: "crown"
        case .user: "person"
        case .agent: "cpu"
        }
    }
}

/// Creates a user, administrator, or AI agent account.
private struct NewAccountSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let actor: AppUser?

    @State private var username = ""
    @State private var displayName = ""
    @State private var role: AccountRole = .user
    @State private var secret = ""
    @State private var confirmation = ""
    @State private var message: String?

    var body: some View {
        Form {
            Picker("Type", selection: $role) {
                ForEach(AccountRole.allCases, id: \.self) { Text($0.description).tag($0) }
            }
            TextField("Username", text: $username)
            TextField("Display name", text: $displayName)
            SecureField(role == .agent ? "Access token (16+ characters)" : "Password (8+ characters)", text: $secret)
            SecureField("Confirm", text: $confirmation)
            if let message {
                Text(message).font(Appearance.base(.caption)).foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420, height: 340)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Create") { create() }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func create() {
        do {
            try AuthService.createAccount(
                username: username, displayName: displayName, role: role,
                secret: secret, confirmation: confirmation, by: actor, context: modelContext
            )
            try modelContext.save()
            dismiss()
        } catch {
            message = error.localizedDescription
        }
    }
}
