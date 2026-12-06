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
    @State private var storyPointsText = ""
    @State private var hoursText = ""
    @State private var draft = WorkItemDraft()

    init(project: Project, defaultType: WorkItemType = .task) {
        self.project = project
        _type = State(initialValue: defaultType)
    }

    /// Sub-tasks take a Story or Task as parent. Other epic-child types take an Epic.
    private var hasParent: Bool {
        type == .subtask || WorkItemRules.epicChildTypes.contains(type)
    }

    private var parentCandidates: [WorkItem] {
        WorkItem.visible(project.items)
            .filter { type == .subtask ? WorkItemRules.subtaskParentTypes.contains($0.type) : $0.type == .epic }
            .sorted { $0.numericId < $1.numericId }
    }

    private var selectedParent: WorkItem? {
        WorkItem.visible(project.items).first { $0.id == parentID }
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

    private var estimateIsValid: Bool {
        switch type.estimateKind {
        case .storyPoints:
            return storyPointsText.trimmed.isEmpty || (Int(storyPointsText.trimmed).map { $0 >= 0 } ?? false)
        case .hours:
            return hoursText.trimmed.isEmpty || (Double(hoursText.trimmed).map { $0 >= 0 } ?? false)
        case .none:
            return true
        }
    }

    private var canCreate: Bool {
        !summary.trimmed.isEmpty && missing.isEmpty && !hasTooLongText && estimateIsValid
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
                    if hasParent {
                        Picker(type == .subtask ? "Parent" : "Parent epic", selection: $parentID) {
                            Text(type == .subtask ? "Choose a Story or Task" : "No parent epic").tag(nil as UUID?)
                            ForEach(parentCandidates) { parent in
                                Text("\(parent.itemKey) \(parent.summary)").tag(Optional(parent.id))
                            }
                        }
                    }
                }

                TicketTypeFields(type: type, draft: $draft)

                estimateSection

                if type == .epic || type == .task {
                    Section("Description (Markdown, up to 15,000 words)") {
                        TextEditor(text: $details)
                            .limitWords($details)
                            .frame(minHeight: 120)
                    }
                }

                Section("People & Dates") {
                    AssigneePicker(title: type == .epic || type == .job ? "Owner" : "Assignee", selection: $assignee)
                    Toggle("Due date", isOn: $hasDueDate)
                    if hasDueDate {
                        DatePicker("Due", selection: $dueDate, displayedComponents: .date)
                    }
                }

                Section("Labels") {
                    TextField("Labels", text: $labelsText, prompt: Text("Comma-separated"))
                        .autocapitalizationNever()
                }

                if !missing.isEmpty || hasTooLongText || !estimateIsValid {
                    Section {
                        if !missing.isEmpty {
                            Label("Required: \(missing.joined(separator: ", "))", systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                        }
                        if !estimateIsValid {
                            Label(type.estimateKind == .storyPoints ? "Story points must be a whole number, 0 or more." : "Hours must be a number, 0 or more.", systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.red)
                        }
                        if hasTooLongText {
                            Label("A long-text field is over 10,000 characters.", systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.red)
                        }
                    }
                }
            }
            .frame(minWidth: 560, minHeight: 620)
            .onChange(of: type) { _, _ in parentID = nil }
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
                TextField("Story points", text: $storyPointsText)
            }
        case .hours:
            Section("Estimate") {
                TextField("Hours", text: $hoursText)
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

        var values = draft
        values.storyPoints = type == .story ? Int(storyPointsText.trimmed) : nil
        values.hoursEstimate = (type == .task || type == .subtask) ? Double(hoursText.trimmed) : nil

        _ = WorkItemService.createItemIfValid(
            in: project,
            type: type,
            summary: summary.trimmed,
            details: type == .epic || type == .task ? details : "",
            priority: priority,
            assignee: assignee.trimmed,
            labels: labels,
            dueDate: hasDueDate ? dueDate : nil,
            parent: hasParent ? selectedParent : nil,
            draft: values,
            context: modelContext
        )
        dismiss()
    }
}
