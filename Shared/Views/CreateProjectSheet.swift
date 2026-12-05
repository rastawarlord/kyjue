import SwiftUI
import SwiftData

struct CreateProjectSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var existingProjects: [Project]

    var onCreate: (Project) -> Void

    @State private var name = ""
    @State private var key = ""
    @State private var category = "Software"
    @State private var lead = ""
    @State private var projectDescription = ""

    private var normalizedKey: String { Project.normalizedKey(key) }

    private var keyError: String? {
        if normalizedKey.isEmpty { return nil }
        if !Project.isValidKey(normalizedKey) { return "Key must be 2–5 letters." }
        if existingProjects.contains(where: { $0.key == normalizedKey }) { return "A project with this key already exists." }
        return nil
    }

    private var canCreate: Bool {
        !name.trimmed.isEmpty && Project.isValidKey(normalizedKey) && keyError == nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Project") {
                    TextField("Name", text: $name)
                    TextField("Key (e.g. KJU)", text: $key)
                        .autocapitalizationCharacters()
                        .autocorrectionDisabled()
                        .onChange(of: key) { _, newValue in
                            let normalized = Project.normalizedKey(newValue)
                            if normalized != newValue { key = normalized }
                        }
                    if let keyError {
                        Text(keyError).font(Appearance.base(.caption)).foregroundStyle(.red)
                    }
                    TextField("Category", text: $category)
                    TextField("Lead", text: $lead)
                }
                Section("Description") {
                    TextField("What is this project about?", text: $projectDescription, axis: .vertical)
                        .limitWords($projectDescription)
                        .lineLimit(3...6)
                }
            }
            .navigationTitle("New Project")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { create() }
                        .disabled(!canCreate)
                }
            }
        }
    }

    private func create() {
        let project = Project(
            name: name.trimmed,
            key: normalizedKey,
            category: category.trimmed.isEmpty ? "Software" : category.trimmed,
            lead: lead.trimmed,
            projectDescription: projectDescription.trimmed
        )
        modelContext.insert(project)
        onCreate(project)
        dismiss()
    }
}
