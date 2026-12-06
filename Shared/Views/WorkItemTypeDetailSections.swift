import SwiftUI
import SwiftData

/// Detail-view sections for one work item's type-specific fields.
/// Every edit goes through WorkItemService, so it is recorded in the activity log.
struct WorkItemTypeDetailSections: View {
    @Environment(\.modelContext) private var modelContext
    let item: WorkItem
    @State private var showingGoalExample = false

    var body: some View {
        switch item.type {
        case .epic: epicSection
        case .story: storySections
        case .task: estimateSection
        case .subtask: estimateSection
        case .bug: bugSection
        case .changeRequest: changeRequestSections
        case .job: jobSection
        }
    }

    // MARK: - Epic

    private var epicSection: some View {
        Section("Epic") {
            calendarDate("Target start", \.targetStart)
            calendarDate("Target end", \.targetEnd)
            VStack(alignment: .leading, spacing: 6) {
                text("Goal", \.goal, axis: .vertical)
                Button("See an example Epic goal") { showingGoalExample = true }
                    .font(.caption)
            }
        }
        .sheet(isPresented: $showingGoalExample) { EpicGoalExampleView() }
    }

    /// Calendar only: no on/off switch. A date that is not set yet shows today until it is changed.
    private func calendarDate(_ title: String, _ keyPath: ReferenceWritableKeyPath<WorkItem, Date?>) -> some View {
        DatePicker(title, selection: Binding(
            get: { item[keyPath: keyPath] ?? .now },
            set: { newDate in
                WorkItemService.change(item, keyPath, to: newDate, field: title, context: modelContext, describe: Self.describeDate)
            }
        ), displayedComponents: .date)
        .datePickerStyle(.graphical)
    }

    // MARK: - Story

    private var storySections: some View {
        Group {
            Section {
                text("User story", \.userStory, axis: .vertical)
            } header: {
                Text("User story")
            } footer: {
                Text("As a… I want… so that…")
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section {
                text("Acceptance criteria", \.acceptanceCriteria, axis: .vertical)
                if !WorkItemRules.fitsLongText(item.acceptanceCriteria) {
                    Text("Over the 10,000-character limit.").foregroundStyle(.red)
                }
            } header: {
                Text("Acceptance criteria")
            } footer: {
                Text("Required before this story can be Done. Limit 10,000 characters.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            estimateSection
        }
    }

    // MARK: - Bug

    private var bugSection: some View {
        Section("Bug") {
            Picker("Severity", selection: Binding(
                get: { item.severity },
                set: { newValue in
                    WorkItemService.change(item, \.severity, to: newValue, field: "Severity", context: modelContext) { $0?.description ?? "Not set" }
                }
            )) {
                Text("Not set").tag(nil as BugSeverity?)
                ForEach(BugSeverity.allCases) { level in
                    Label(level.description, systemImage: "circle.fill")
                        .foregroundStyle(level.color)
                        .tag(Optional(level))
                }
            }
            text("Affected version", \.affectedVersion)
            text("Steps to reproduce", \.stepsToReproduce, axis: .vertical)
            text("Expected result", \.expectedResult, axis: .vertical)
            text("Actual result", \.actualResult, axis: .vertical)
        }
    }

    // MARK: - Change Request

    private var changeRequestSections: some View {
        Group {
            Section("Change Request") {
                text("Reason", \.changeReason, axis: .vertical)
                text("Impact", \.changeImpact, axis: .vertical)
                text("Risk", \.changeRisk, axis: .vertical)
                text("Rollback plan", \.rollbackPlan, axis: .vertical)
                CommittedTextField(title: "Approver", value: item.approver, allowEmpty: true) { value in
                    WorkItemService.setApprover(value, of: item, context: modelContext)
                }
                optionalDate("Planned date", \.plannedDate)
            }
            if item.project?.requiresChangeRequestApproval == true {
                approvalSection
            }
        }
    }

    private var approvalSection: some View {
        Section {
            if let approvedAt = item.approvedAt {
                LabeledContent("Approved by", value: item.approvedBy)
                LabeledContent("Approved on", value: approvedAt.formatted(date: .abbreviated, time: .shortened))
            } else if item.approver.trimmed.isEmpty {
                Text("Name an approver above to request approval.").foregroundStyle(.secondary)
            } else {
                Text("Waiting for \(item.approver) to approve.").foregroundStyle(.secondary)
                Button("Approve") {
                    WorkItemService.approve(item, context: modelContext)
                }
                .disabled(!WorkItemService.canApprove(item))
                if !WorkItemService.canApprove(item) {
                    Text("Only \(item.approver) can record this approval.")
                        .font(Appearance.base(.caption))
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Approval")
        } footer: {
            Text("Required before this Change Request can be Done. Turned on per project in Settings → Workflow.")
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Job

    private var jobSection: some View {
        Section("Job") {
            text("Schedule or trigger", \.schedule)
            text("Inputs and outputs", \.inputsOutputs, axis: .vertical)
            text("Runbook link", \.runbookLink)
        }
    }

    // MARK: - Estimates

    @ViewBuilder
    private var estimateSection: some View {
        switch item.type.estimateKind {
        case .storyPoints:
            Section("Estimate") {
                EstimateRow(
                    title: "Story points",
                    current: item.storyPoints.map { String($0) } ?? "",
                    isValid: { (Int($0).map { $0 >= 0 }) ?? false },
                    message: "Story points must be a whole number, 0 or more.",
                    commit: { value in
                        WorkItemService.change(item, \.storyPoints, to: Int(value), field: "Story Points", context: modelContext) { $0.map { String($0) } ?? "None" }
                    }
                )
            }
        case .hours:
            Section("Estimate") {
                EstimateRow(
                    title: "Hours",
                    current: item.hoursEstimate.map { String($0) } ?? "",
                    isValid: { (Double($0).map { $0 >= 0 }) ?? false },
                    message: "Hours must be a number, 0 or more.",
                    commit: { value in
                        WorkItemService.change(item, \.hoursEstimate, to: Double(value), field: "Hours Estimate", context: modelContext) { $0.map { String($0) } ?? "None" }
                    }
                )
            }
        case .none:
            EmptyView()
        }
    }

    // MARK: - Helpers

    /// A committed text row for one String field. Empty is allowed and stored as "".
    private func text(_ title: String, _ keyPath: ReferenceWritableKeyPath<WorkItem, String>, axis: Axis = .horizontal) -> some View {
        CommittedTextField(title: title, value: item[keyPath: keyPath], axis: axis, allowEmpty: true, wordLimited: axis == .vertical) { value in
            WorkItemService.changeLongText(item, keyPath, to: value, field: title, context: modelContext)
        }
    }

    /// An optional date: a toggle to set or clear it, and a picker while it is set.
    private func optionalDate(_ title: String, _ keyPath: ReferenceWritableKeyPath<WorkItem, Date?>) -> some View {
        Group {
            Toggle(title, isOn: Binding(
                get: { item[keyPath: keyPath] != nil },
                set: { isOn in
                    let value: Date? = isOn ? (item[keyPath: keyPath] ?? .now) : nil
                    WorkItemService.change(item, keyPath, to: value, field: title, context: modelContext, describe: Self.describeDate)
                }
            ))
            if let date = item[keyPath: keyPath] {
                DatePicker(title, selection: Binding(
                    get: { date },
                    set: { newDate in
                        WorkItemService.change(item, keyPath, to: newDate, field: title, context: modelContext, describe: Self.describeDate)
                    }
                ), displayedComponents: .date)
            }
        }
    }

    private static func describeDate(_ date: Date?) -> String {
        date.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "None"
    }
}

/// One estimate field. It commits on Return or when focus leaves. A bad value stays visible with a message and is not saved.
struct EstimateRow: View {
    let title: String
    let current: String
    let isValid: (String) -> Bool
    let message: String
    let commit: (String) -> Void

    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField(title, text: $draft)
                .focused($isFocused)
                .onSubmit(save)
                .onChange(of: isFocused) { _, focused in
                    if !focused { save() }
                }
                .onAppear { draft = current }
            if !isValidDraft {
                Text(message)
                    .font(Appearance.base(.caption))
                    .foregroundStyle(.red)
            }
        }
    }

    private var isValidDraft: Bool {
        let text = draft.trimmed
        return text.isEmpty || isValid(text)
    }

    private func save() {
        let text = draft.trimmed
        guard isValidDraft else { return }
        if text != current { commit(text) }
    }
}

extension BugSeverity {
    /// Severity colors from the agreed scheme: Critical red, High orange, Medium yellow, Low green.
    var color: Color {
        switch self {
        case .critical: .red
        case .high: .orange
        case .medium: .yellow
        case .low: .green
        }
    }
}
