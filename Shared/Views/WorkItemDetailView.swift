import SwiftUI
import SwiftData

struct WorkItemDetailView: View {
    @Environment(\.modelContext) private var modelContext
    let item: WorkItem

    @State private var isEditingDescription = false
    @State private var descriptionDraft = ""
    @State private var newSubtaskTitle = ""
    @State private var newLabel = ""
    @State private var newComment = ""
    @State private var askAgentName = ""
    @State private var question = ""
    @Query(sort: \AppUser.displayName) private var users: [AppUser]
    @State private var activitySegment: ActivitySegment = .comments
    @State private var confirmingRestore = false

    enum ActivitySegment: String, CaseIterable, Identifiable {
        case comments = "Comments"
        case history = "Activity History"

        var id: String { rawValue }
    }

    /// Sub-tasks: Stories and Tasks in the project. Other epic-child types: Epics. Never the item itself.
    private var parentCandidates: [WorkItem] {
        WorkItem.visible(item.project?.items ?? [])
            .filter { candidate in
                candidate.id != item.id && (item.type == .subtask
                    ? WorkItemRules.subtaskParentTypes.contains(candidate.type)
                    : candidate.type == .epic)
            }
            .sorted { $0.numericId < $1.numericId }
    }

    private var sortedChildren: [WorkItem] {
        item.children.sorted { $0.numericId < $1.numericId }
    }

    private var activeAgentNames: [String] {
        users.filter { $0.role == .agent && $0.isActive }.map(\.displayName)
    }

    private var sortedComments: [ItemComment] {
        item.comments.sorted { $0.createdAt < $1.createdAt }
    }

    private var sortedActivity: [ActivityLog] {
        item.activityLogs.sorted { $0.timestamp > $1.timestamp }
    }

    /// Two-way binding for pickers and toggles. Every set is recorded in the activity log.
    private func binding<Value: Equatable & CustomStringConvertible>(
        _ keyPath: ReferenceWritableKeyPath<WorkItem, Value>,
        field: String
    ) -> Binding<Value> {
        Binding(
            get: { item[keyPath: keyPath] },
            set: { newValue in
                WorkItemService.change(item, keyPath, to: newValue, field: field, context: modelContext)
            }
        )
    }

    var body: some View {
        Form {
            Section("Work Item") {
                HStack {
                    Label(item.itemKey, systemImage: item.type.symbolName)
                        .font(Appearance.base(.subheadline).monospaced())
                        .foregroundStyle(.secondary)
                    Spacer()
                    StatusBadge(status: item.status)
                }
                CommittedTextField(title: "Summary", value: item.summary) { newSummary in
                    WorkItemService.change(item, \.summary, to: newSummary, field: "Summary", context: modelContext)
                }
            }

            if item.archived {
                Section("Archive") {
                    Label("Archived. Hidden from lists and counts.", systemImage: "archivebox")
                        .foregroundStyle(.secondary)
                    Button("Restore from archive") { confirmingRestore = true }
                }
            }

            Section("Details") {
                Picker("Type", selection: binding(\.type, field: "Type")) {
                    ForEach(WorkItemType.allCases) { Text($0.description).tag($0) }
                }
                Picker("Status", selection: Binding(
                    get: { item.status },
                    set: { WorkItemService.changeStatus(of: item, to: $0, context: modelContext) }
                )) {
                    ForEach(WorkItemStatus.allCases) { Text($0.description).tag($0) }
                }
                if BugPersistenceRules.breaches(item) {
                    Label("Past its PI. Convert to a feature request.", systemImage: "calendar.badge.exclamationmark")
                        .font(Appearance.base(.caption))
                        .foregroundStyle(.orange)
                }
                if !WorkItemRules.missingForDone(item).isEmpty {
                    Label("Required before Done: \(WorkItemRules.missingForDone(item).joined(separator: ", "))", systemImage: "exclamationmark.triangle")
                        .font(Appearance.base(.caption))
                        .foregroundStyle(.orange)
                }
                CommittedTextField(title: "Close statement", value: item.closeStatement, allowEmpty: true) { newText in
                    WorkItemService.setCloseStatement(newText, of: item, context: modelContext)
                }
                if item.closeStatement.trimmed.isEmpty {
                    Label("Required before Done: Close statement (say how it was closed)", systemImage: "exclamationmark.triangle")
                        .font(Appearance.base(.caption))
                        .foregroundStyle(.orange)
                }
                if item.type == .subtask || WorkItemRules.epicChildTypes.contains(item.type) {
                    Picker(item.type == .subtask ? "Parent" : "Parent epic", selection: Binding(
                        get: { item.parent?.id },
                        set: { id in
                            WorkItemService.setParent(parentCandidates.first { $0.id == id }, of: item, context: modelContext)
                        }
                    )) {
                        Text(item.type == .subtask ? "None" : "No parent epic").tag(nil as UUID?)
                        ForEach(parentCandidates) { candidate in
                            Text("\(candidate.itemKey) \(candidate.summary)").tag(Optional(candidate.id))
                        }
                    }
                }
                Picker("Sprint", selection: Binding(
                    get: { item.sprint?.id },
                    set: { id in
                        let target = item.project?.sprints.first { $0.id == id }
                        SprintService.assign(item, to: target, context: modelContext)
                    }
                )) {
                    Text("Backlog").tag(nil as UUID?)
                    ForEach(item.project?.sprints.sorted { $0.startDate < $1.startDate } ?? []) { sprint in
                        Text("\(sprint.name) (\(sprint.state.description))").tag(Optional(sprint.id))
                    }
                }
                Picker("Priority", selection: binding(\.priority, field: "Priority")) {
                    ForEach(WorkItemPriority.allCases) { Text($0.description).tag($0) }
                }
                Picker("Resolution", selection: binding(\.resolution, field: "Resolution")) {
                    ForEach(WorkItemResolution.allCases) { Text($0.description).tag($0) }
                }
                Toggle("Due date", isOn: Binding(
                    get: { item.dueDate != nil },
                    set: { enabled in
                        WorkItemService.change(item, \.dueDate, to: enabled ? .now : nil, field: "Due Date", context: modelContext) { date in
                            date.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "None"
                        }
                    }
                ))
                if let due = item.dueDate {
                    DatePicker("Due", selection: Binding(
                        get: { due },
                        set: { newDate in
                            WorkItemService.change(item, \.dueDate, to: newDate, field: "Due Date", context: modelContext) { date in
                                date.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "None"
                            }
                        }
                    ), displayedComponents: .date)
                }
                LabeledContent("Created", value: item.createdAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Updated", value: item.updatedAt.formatted(date: .abbreviated, time: .shortened))
            }

            Section("People") {
                AssigneePicker(title: "Assignee", selection: Binding(
                    get: { item.assignee },
                    set: { value in
                        WorkItemService.change(item, \.assignee, to: value, field: "Assignee", context: modelContext, describe: { $0.isEmpty ? "Unassigned" : $0 })
                    }
                ))
                LabeledContent("Reporter", value: item.reporter.isEmpty ? "—" : item.reporter)
                LabeledContent("Creator", value: item.creator.isEmpty ? "—" : item.creator)
            }

            WorkItemTypeDetailSections(item: item)
            TimeTrackingSection(item: item)
            CustomFieldsSection(item: item)
            labelsSection
            if item.type == .epic || item.type == .task || !item.details.isEmpty {
                descriptionSection
            }
            childrenSection
            activitySection
        }
        .navigationTitle(item.itemKey)
        .inlineNavigationTitle()
        .focusedSceneValue(\.selectedItem, ItemRef(id: item.id, itemKey: item.itemKey, summary: item.summary, status: item.status))
        .sheet(isPresented: $confirmingRestore) {
            ArchiveRestoreSheet(item: item)
        }
    }

    // MARK: - Labels

    private var labelsSection: some View {
        Section("Labels") {
            if !item.labels.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(item.labels, id: \.self) { label in
                            HStack(spacing: 4) {
                                Text(label)
                                Button {
                                    removeLabel(label)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                            }
                            .font(Appearance.base(.caption))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Appearance.accent.opacity(0.15)))
                        }
                    }
                }
            }
            HStack {
                TextField("Add label", text: $newLabel)
                    .autocapitalizationNever()
                    .onSubmit(addLabel)
                Button("Add", action: addLabel)
                    .disabled(newLabel.trimmed.isEmpty)
            }
        }
    }

    private func addLabel() {
        let label = newLabel.trimmed
        newLabel = ""
        guard !label.isEmpty, !item.labels.contains(label) else { return }
        WorkItemService.change(item, \.labels, to: item.labels + [label], field: "Labels", context: modelContext, describe: { $0.isEmpty ? "None" : $0.joined(separator: ", ") })
    }

    private func removeLabel(_ label: String) {
        WorkItemService.change(item, \.labels, to: item.labels.filter { $0 != label }, field: "Labels", context: modelContext, describe: { $0.isEmpty ? "None" : $0.joined(separator: ", ") })
    }

    // MARK: - Description (Markdown editor + preview)

    private var descriptionSection: some View {
        Section("Description") {
            if isEditingDescription {
                TextEditor(text: $descriptionDraft)
                    .limitWords($descriptionDraft)
                    .frame(minHeight: 140)
                    .font(Appearance.base(.body).monospaced())
                Text("Preview").font(Appearance.base(.caption)).foregroundStyle(.secondary)
                MarkdownText(source: descriptionDraft)
                HStack {
                    Button("Cancel", role: .cancel) {
                        isEditingDescription = false
                    }
                    Spacer()
                    Button("Save") {
                        WorkItemService.changeLongText(item, \.details, to: descriptionDraft, field: "Description", context: modelContext)
                        isEditingDescription = false
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!WorkItemRules.fitsLongText(descriptionDraft))
                }
            } else {
                MarkdownText(source: item.details)
                Button("Edit") {
                    descriptionDraft = item.details
                    isEditingDescription = true
                }
            }
        }
    }

    // MARK: - Sub-tasks / children

    private var childrenSection: some View {
        Section {
            if item.children.isEmpty {
                Text("No sub-tasks yet.").foregroundStyle(.secondary)
            } else {
                ChildProgressBar(done: item.childProgress.done, total: item.childProgress.total)
                ForEach(sortedChildren) { child in
                    HStack {
                        Button {
                            let next: WorkItemStatus = child.status == .done ? .todo : .done
                            WorkItemService.changeStatus(of: child, to: next, context: modelContext)
                        } label: {
                            Image(systemName: child.status == .done ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(child.status == .done ? .green : .secondary)
                        }
                        .buttonStyle(.plain)
                        NavigationLink {
                            WorkItemDetailView(item: child)
                        } label: {
                            WorkItemRow(item: child)
                        }
                    }
                }
            }
            if WorkItemRules.subtaskParentTypes.contains(item.type) {
                HStack {
                    TextField("Add sub-task", text: $newSubtaskTitle)
                        .onSubmit(addSubtask)
                    Button("Add Sub-task", systemImage: "plus", action: addSubtask)
                        .labelStyle(.iconOnly)
                        .disabled(newSubtaskTitle.trimmed.isEmpty)
                }
            }
        } header: {
            Text("Sub-tasks & Child Items")
        }
    }

    private func addSubtask() {
        let title = newSubtaskTitle.trimmed
        newSubtaskTitle = ""
        guard !title.isEmpty, let project = item.project else { return }
        WorkItemService.createItem(in: project, type: .subtask, summary: title, parent: item, context: modelContext)
    }

    // MARK: - Comments / Activity

    private var activitySection: some View {
        Section {
            Picker("View", selection: $activitySegment) {
                ForEach(ActivitySegment.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch activitySegment {
            case .comments:
                HStack {
                    TextField("Add a comment", text: $newComment, axis: .vertical)
                        .limitWords($newComment)
                    Button("Post") {
                        WorkItemService.addComment(newComment, to: item, context: modelContext)
                        newComment = ""
                    }
                    .disabled(newComment.trimmed.isEmpty)
                }
                if !activeAgentNames.isEmpty {
                    Picker("Agent", selection: $askAgentName) {
                        Text("Choose an agent").tag("")
                        ForEach(activeAgentNames, id: \.self) { Text($0).tag($0) }
                    }
                    HStack {
                        TextField("Ask the agent a question", text: $question, axis: .vertical)
                            .limitWords($question)
                        Button("Ask") {
                            if WorkItemService.askAgent(question, agent: askAgentName, of: item, context: modelContext) {
                                question = ""
                            }
                        }
                        .disabled(askAgentName.isEmpty || question.trimmed.isEmpty)
                    }
                }
                ForEach(sortedComments) { comment in
                    VStack(alignment: .leading, spacing: 4) {
                        if AgentQuestionRules.isQuestion(comment) {
                            Text("Question").font(Appearance.base(.caption2)).foregroundStyle(.secondary)
                        }
                        Text(comment.body)
                        Text("\(comment.author) · \(comment.createdAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(Appearance.base(.caption))
                            .foregroundStyle(.secondary)
                    }
                }
            case .history:
                if sortedActivity.isEmpty {
                    Text("No changes recorded.").foregroundStyle(.secondary)
                }
                ForEach(sortedActivity) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.sentence)
                            .font(Appearance.base(.subheadline))
                        Text("\(entry.oldValue.isEmpty ? "—" : entry.oldValue) → \(entry.newValue)")
                            .font(Appearance.base(.caption))
                            .foregroundStyle(.secondary)
                        Text(entry.timestamp.formatted(date: .abbreviated, time: .shortened))
                            .font(Appearance.base(.caption2))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        } header: {
            Text("Activity")
        }
    }
}
