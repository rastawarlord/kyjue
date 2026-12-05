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
    @State private var parentID: UUID?
    @State private var draft = WorkItemDraft()

    init(project: Project, defaultType: WorkItemType = .task) {
        self.project = project
        _type = State(initialValue: defaultType)
    }

    private var parentCandidates: [WorkItem] {
        project.items
            .filter { WorkItemRules.subtaskParentTypes.contains($0.type) }
            .sorted { $0.numericId < $1.numericId }
    }

    private var selectedParent: WorkItem? {
        project.items.first { $0.id == parentID }
    }

    /// Required fields that are still missing for the chosen type.
    private var missing: [String] {
        WorkItemRules.missingForCreate(type: type, acceptanceCriteria: draft.acceptanceCriteria, parent: selectedParent)
    }

    private var hasTooLongText: Bool {
        !WorkItemRules.fitsLongText(details)
            || !WorkItemRules.fitsLongText(draft.acceptanceCriteria)
            || !WorkItemRules.fitsLongText(draft.userStory)
    }

    private var canCreate: Bool {
        !summary.trimmed.isEmpty && missing.isEmpty && !hasTooLongText
    }

    private var summaryTitle: String {
        type == .subtask ? "Short description" : "Summary"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Essentials") {
                    Picker("Type", selection: $type) {
                        ForEach(WorkItemType.allCases) { Text($0.description).tag($0) }
                    }
                    TextField(summaryTitle, text: $summary)
                    Picker("Priority", selection: $priority) {
                        ForEach(WorkItemPriority.allCases) { Text($0.description).tag($0) }
                    }
                    if type == .subtask {
                        Picker("Parent", selection: $parentID) {
                            Text("Choose a Story or Task").tag(nil as UUID?)
                            ForEach(parentCandidates) { parent in
                                Text("\(parent.itemKey) \(parent.summary)").tag(Optional(parent.id))
                            }
                        }
                    }
                }

                TicketTypeFields(type: type, draft: $draft)

                estimateSection

                if type == .epic || type == .task {
                    Section("Description (Markdown, up to 10,000 characters)") {
                        TextEditor(text: $details)
                            .frame(minHeight: 120)
                    }
                }

                Section("People & Dates") {
                    TextField(type == .epic || type == .job ? "Owner" : "Assignee", text: $assignee)
                    Toggle("Due date", isOn: $hasDueDate)
                    if hasDueDate {
                        DatePicker("Due", selection: $dueDate, displayedComponents: .date)
                    }
                }

                Section("Labels") {
                    TextField("Comma-separated labels", text: $labelsText)
                        .autocapitalizationNever()
                }

                if !missing.isEmpty || hasTooLongText {
                    Section {
                        if !missing.isEmpty {
                            Label("Required: \(missing.joined(separator: ", "))", systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                        }
                        if hasTooLongText {
                            Label("A long-text field is over 10,000 characters.", systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.red)
                        }
                    }
                }
            }
            .navigationTitle("Create \(type.description)")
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

    @ViewBuilder
    private var estimateSection: some View {
        switch type.estimateKind {
        case .storyPoints:
            Section("Estimate") {
                TextField("Story points", value: $draft.storyPoints, format: .number)
            }
        case .hours:
            Section("Estimate") {
                TextField("Hours", value: $draft.hoursEstimate, format: .number)
            }
        case .none:
            EmptyView()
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
            details: type == .epic || type == .task ? details : "",
            priority: priority,
            assignee: assignee.trimmed,
            labels: labels,
            dueDate: hasDueDate ? dueDate : nil,
            parent: type == .subtask ? selectedParent : nil,
            draft: draft,
            context: modelContext
        )
        dismiss()
    }
}
