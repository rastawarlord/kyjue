import SwiftUI
import SwiftData

struct CreateWorkItemSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let project: Project

    @State private var type: WorkItemType
    @State private var summary = ""
    @State private var details = ""
    @State private var priority: WorkItemPriority = .medium
    @State private var assignee = ""
    @State private var labelsText = ""
    @State private var hasDueDate = false
    @State private var dueDate = Date.now

    init(project: Project, defaultType: WorkItemType = .task) {
        self.project = project
        _type = State(initialValue: defaultType)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Essentials") {
                    Picker("Type", selection: $type) {
                        ForEach(WorkItemType.allCases) { Text($0.description).tag($0) }
                    }
                    TextField("Summary", text: $summary)
                    Picker("Priority", selection: $priority) {
                        ForEach(WorkItemPriority.allCases) { Text($0.description).tag($0) }
                    }
                }

                Section("Description (Markdown)") {
                    TextEditor(text: $details)
                        .frame(minHeight: 120)
                }

                Section("People & Dates") {
                    TextField("Assignee", text: $assignee)
                    Toggle("Due date", isOn: $hasDueDate)
                    if hasDueDate {
                        DatePicker("Due", selection: $dueDate, displayedComponents: .date)
                    }
                }

                Section("Labels") {
                    TextField("Comma-separated labels", text: $labelsText)
                        .textInputAutocapitalization(.never)
                }
            }
            .navigationTitle("Create Work Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { create() }
                        .disabled(summary.trimmed.isEmpty)
                }
            }
        }
    }

    private func create() {
        let labels = labelsText
            .split(separator: ",")
            .map { String($0).trimmed }
            .filter { !$0.isEmpty }

        WorkItemService.createItem(
            in: project,
            type: type,
            summary: summary.trimmed,
            details: details,
            priority: priority,
            assignee: assignee.trimmed,
            labels: labels,
            dueDate: hasDueDate ? dueDate : nil,
            context: modelContext
        )
        dismiss()
    }
}
