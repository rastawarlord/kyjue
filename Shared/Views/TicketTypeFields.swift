import SwiftUI

/// Create-form fields for one work item type (see docs/ticket-types.md).
struct TicketTypeFields: View {
    let type: WorkItemType
    @Binding var draft: WorkItemDraft

    var body: some View {
        switch type {
        case .epic: epicFields
        case .story: storyFields
        case .task: EmptyView()
        case .subtask: EmptyView()
        case .bug: bugFields
        case .changeRequest: changeRequestFields
        case .job: jobFields
        }
    }

    // MARK: - Epic

    @ViewBuilder
    private var epicFields: some View {
        Section("Epic") {
            TextField("Goal", text: $draft.goal, axis: .vertical)
                .limitWords($draft.goal)
            optionalDate("Target start", $draft.targetStart)
            optionalDate("Target end", $draft.targetEnd)
        }
    }

    // MARK: - Story

    @ViewBuilder
    private var storyFields: some View {
        Section {
            TextEditor(text: $draft.userStory).limitWords($draft.userStory).frame(minHeight: 70)
        } header: {
            Text("User story")
        } footer: {
            Text("As a… I want… so that…")
                .fixedSize(horizontal: false, vertical: true)
        }
        Section {
            TextEditor(text: $draft.acceptanceCriteria).limitWords($draft.acceptanceCriteria).frame(minHeight: 100)
            if !WorkItemRules.fitsLongText(draft.acceptanceCriteria) {
                Text("Over the 10,000-character limit.").foregroundStyle(.red)
            }
        } header: {
            Text("Acceptance criteria (required)")
        } footer: {
            Text("Required to create, and must be filled in before the story can be Done.")
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Bug

    @ViewBuilder
    private var bugFields: some View {
        Section("Bug") {
            Picker("Severity", selection: $draft.severity) {
                Text("Not set").tag(nil as BugSeverity?)
                ForEach(BugSeverity.allCases) { level in
                    Label(level.description, systemImage: "circle.fill")
                        .foregroundStyle(level.color)
                        .tag(Optional(level))
                }
            }
            TextField("Environment", text: $draft.environment)
            TextField("Affected version", text: $draft.affectedVersion)
        }
        Section("Steps to reproduce") {
            TextEditor(text: $draft.stepsToReproduce).limitWords($draft.stepsToReproduce).frame(minHeight: 70)
        }
        Section("Expected result") {
            TextEditor(text: $draft.expectedResult).limitWords($draft.expectedResult).frame(minHeight: 50)
        }
        Section("Actual result") {
            TextEditor(text: $draft.actualResult).limitWords($draft.actualResult).frame(minHeight: 50)
        }
    }

    // MARK: - Change Request

    @ViewBuilder
    private var changeRequestFields: some View {
        Section("Change Request") {
            TextField("Reason", text: $draft.changeReason, axis: .vertical)
                .limitWords($draft.changeReason)
            TextField("Impact", text: $draft.changeImpact, axis: .vertical)
                .limitWords($draft.changeImpact)
            TextField("Risk", text: $draft.changeRisk, axis: .vertical)
                .limitWords($draft.changeRisk)
            TextField("Rollback plan", text: $draft.rollbackPlan, axis: .vertical)
                .limitWords($draft.rollbackPlan)
            TextField("Approver", text: $draft.approver)
            optionalDate("Planned date", $draft.plannedDate)
        }
    }

    // MARK: - Job

    @ViewBuilder
    private var jobFields: some View {
        Section("Job") {
            TextField("Schedule or trigger", text: $draft.schedule)
            TextField("Inputs and outputs", text: $draft.inputsOutputs, axis: .vertical)
                .limitWords($draft.inputsOutputs)
            TextField("Runbook link", text: $draft.runbookLink)
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    private func optionalDate(_ title: String, _ binding: Binding<Date?>) -> some View {
        Toggle(title, isOn: Binding(
            get: { binding.wrappedValue != nil },
            set: { binding.wrappedValue = $0 ? (binding.wrappedValue ?? .now) : nil }
        ))
        if let date = binding.wrappedValue {
            DatePicker(title, selection: Binding(get: { date }, set: { binding.wrappedValue = $0 }), displayedComponents: .date)
                .labelsHidden()
        }
    }
}
