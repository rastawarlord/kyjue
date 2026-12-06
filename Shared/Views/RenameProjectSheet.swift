import SwiftUI
import SwiftData

/// Renames the project after a plain-language warning. Every rename goes through here, from Home and from the Administrator panel.
/// ProjectRenameService checks that someone is signed in. A successful rename records one undoable entry in Change History. Cancel is the only button with a keyboard shortcut.
struct RenameProjectSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let project: Project

    @State private var newName: String
    @State private var message: String?

    init(project: Project) {
        self.project = project
        _newName = State(initialValue: project.name)
    }

    private var trimmedName: String { newName.trimmed }
    private var isEmpty: Bool { trimmedName.isEmpty }
    private var isUnchanged: Bool { trimmedName == project.name }

    var body: some View {
        NavigationStack {
            Form {
                Section("New name") {
                    TextField("Project name", text: $newName)
                    if isEmpty {
                        Text("Enter a name. A name made only of spaces is not allowed.")
                            .font(Appearance.base(.caption))
                            .foregroundStyle(.red)
                    }
                }

                Section("Where the name is used") {
                    Text("The name is the Home page title. On the Board it appears under the board title, which is set separately. It also shows in the project picker, the project menu, the Custom Fields heading, the Administrator panel, and the Apple Watch app title.")
                    Text("Every backup file made from this project saves the name. CSV exports and activity logs are named with the project key, and their contents do not include the project name, so they do not change.")
                }

                Section("Pros") {
                    Text("A clear name tells your team which project they are working in.")
                }

                Section("Cons and risks") {
                    Text("Backups made before the rename still hold the old name. Restoring one with its original names brings the old name back.")
                    Text("Item keys do not change. The key stays fixed, so existing item keys remain valid.")
                    Text("Undo: this change can be undone from Change History. Undo restores the old name only while this entry is still in the history. The history keeps the newest 500 entries, so an old entry can drop out.")
                }

                Section("What changes") {
                    Text("Only the project name changes. The key, items, sprints, and program increments stay as they are.")
                }

                if let message {
                    Section {
                        Text(message)
                            .font(Appearance.base(.callout))
                            .foregroundStyle(.red)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Rename Project")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Rename Project") { rename() }
                        .disabled(isEmpty || isUnchanged)
                }
            }
        }
        .frame(minWidth: 460, minHeight: 520)
    }

    private func rename() {
        let previous = project.name
        let value = trimmedName
        guard !value.isEmpty, value != previous else { return }
        do {
            try ProjectRenameService.rename(project, to: value)
            try modelContext.save()
            ChangeHistory.shared.record(
                "Renamed project from \(previous) to \(value)",
                actor: AuthSession.shared.current?.username ?? "Unknown",
                steps: [.projectName(projectID: project.id, previous: previous)]
            )
            dismiss()
        } catch {
            project.name = previous
            message = "The name was not changed: \(error.localizedDescription)"
        }
    }
}
