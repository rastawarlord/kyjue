import SwiftUI
import SwiftData

/// Time on a work item. Task and Sub-task show their estimate, logged time, and a log form.
/// Story and Epic show the rolled-up estimate of every Task and Sub-task below them.
struct TimeTrackingSection: View {
    @Environment(\.modelContext) private var modelContext
    let item: WorkItem

    @State private var hoursText = ""
    @State private var minutesText = ""
    @State private var note = ""

    var body: some View {
        if WorkLogService.canLogTime(on: item) {
            ownTimeSection
        } else if !item.children.isEmpty {
            rollupSection
        }
    }

    private var ownTimeSection: some View {
        Section("Time") {
            LabeledContent("Estimate", value: WorkLogService.format(item.originalEstimateSeconds))
            LabeledContent("Logged", value: WorkLogService.format(item.loggedSeconds))
            LabeledContent("Remaining", value: WorkLogService.format(item.remainingEstimateSeconds))

            HStack {
                TextField("Hours", text: $hoursText)
                    .frame(width: 70)
                TextField("Minutes", text: $minutesText)
                    .frame(width: 80)
                TextField("What did you do?", text: $note)
                Button("Log Time", action: logTime)
                    .disabled(loggedAmount <= 0)
            }

            ForEach(sortedEntries) { entry in
                HStack {
                    Text(WorkLogService.format(entry.timeSpentSeconds))
                        .monospacedDigit()
                        .frame(width: 80, alignment: .leading)
                    Text(entry.note.isEmpty ? "No note" : entry.note)
                        .foregroundStyle(entry.note.isEmpty ? .secondary : .primary)
                    Spacer()
                    Text(entry.author)
                        .foregroundStyle(.secondary)
                    Text(entry.loggedAt.formatted(date: .abbreviated, time: .shortened))
                        .foregroundStyle(.secondary)
                }
                .font(.callout)
            }
        }
    }

    private var rollupSection: some View {
        let rollup = WorkLogService.rollup(of: item)
        return Section("Time (all child items)") {
            LabeledContent("Estimate", value: WorkLogService.format(rollup.original))
            LabeledContent("Remaining", value: WorkLogService.format(rollup.remaining))
        }
    }

    private var sortedEntries: [WorkLogEntry] {
        item.workLogs.sorted { $0.loggedAt > $1.loggedAt }
    }

    /// Hours and minutes typed in the form, as seconds. Invalid or negative input counts as zero.
    private var loggedAmount: Int {
        let hours = Int(hoursText.trimmed) ?? 0
        let minutes = Int(minutesText.trimmed) ?? 0
        guard hours >= 0, minutes >= 0 else { return 0 }
        return hours * 3600 + minutes * 60
    }

    private func logTime() {
        guard WorkLogService.log(seconds: loggedAmount, note: note, on: item, context: modelContext) else { return }
        hoursText = ""
        minutesText = ""
        note = ""
    }
}
