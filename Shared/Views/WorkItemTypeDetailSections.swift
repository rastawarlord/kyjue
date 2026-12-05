import SwiftUI
import SwiftData

/// Detail-view sections for one work item's type-specific fields.
/// Every edit goes through WorkItemService, so it is recorded in the activity log.
struct WorkItemTypeDetailSections: View {
    @Environment(\.modelContext) private var modelContext
    let item: WorkItem

    var body: some View {
        switch item.type {
        case .epic: epicSection
        case .story: storySections
        case .task: estimateSection
        case .subtask: estimateSection
        case .bug: bugSection
        case .changeRequest: changeRequestSection
        case .job: jobSection
        }
    }

    // MARK: - Epic

    private var epicSection: some View {
        Section("Epic") {
            text("Goal", \.goal, axis: .vertical)
            optionalDate("Target start", \.targetStart)
            optionalDate("Target end", \.targetEnd)
        }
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

    private var changeRequestSection: some View {
        Section("Change Request") {
            text("Reason", \.changeReason, axis: .vertical)
            text("Impact", \.changeImpact, axis: .vertical)
            text("Risk", \.changeRisk, axis: .vertical)
            text("Rollback plan", \.rollbackPlan, axis: .vertical)
            text("Approver", \.approver)
            optionalDate("Planned date", \.plannedDate)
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
                CommittedTextField(title: "Story points", value: item.storyPoints.map(String.init) ?? "", allowEmpty: true) { value in
                    let points = Int(value)
                    guard value.isEmpty || (points ?? -1) >= 0 else { return }
                    WorkItemService.change(item, \.storyPoints, to: value.isEmpty ? nil : points, field: "Story Points", context: modelContext) { $0.map { String($0) } ?? "None" }
                }
            }
        case .hours:
            Section("Estimate") {
                CommittedTextField(title: "Hours", value: item.hoursEstimate.map { String($0) } ?? "", allowEmpty: true) { value in
                    let hours = Double(value)
                    guard value.isEmpty || (hours ?? -1) >= 0 else { return }
                    WorkItemService.change(item, \.hoursEstimate, to: value.isEmpty ? nil : hours, field: "Hours Estimate", context: modelContext) { $0.map { String($0) } ?? "None" }
                }
            }
        case .none:
            EmptyView()
        }
    }

    // MARK: - Helpers

    /// A committed text row for one String field. Empty is allowed and stored as "".
    private func text(_ title: String, _ keyPath: ReferenceWritableKeyPath<WorkItem, String>, axis: Axis = .horizontal) -> some View {
        CommittedTextField(title: title, value: item[keyPath: keyPath], axis: axis, allowEmpty: true) { value in
            WorkItemService.change(item, keyPath, to: value, field: title, context: modelContext) { $0.isEmpty ? "None" : $0 }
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
