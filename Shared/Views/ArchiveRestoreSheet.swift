import SwiftUI
import SwiftData

/// Warning sheet shown before an archived item is restored. Nothing changes until the user taps Restore.
struct ArchiveRestoreSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let item: WorkItem

    var body: some View {
        NavigationStack {
            Form {
                Section("Where it goes") {
                    Text(ArchiveRestoreRules.destinationText(for: item))
                }
                Section("Pros") {
                    Text("It can be worked again. Its status, fields, and history stay as they are.")
                }
                Section("Cons") {
                    Text("It returns to the open lists and counts: Board, Home, Timeline, Backlog, Epics, and Watch.")
                    Text("Sprint progress and the burndown change, because the item counts again.")
                    Text("A Done item stays Done, so it still shows as finished until someone changes it.")
                }
                Section("Risks") {
                    if ArchiveRestoreRules.clearsSprint(for: item) {
                        Text("Its sprint is closed. Restoring removes the item from that sprint's plan.")
                    }
                    Text("Change History cannot undo this restore. The item's Activity History records it.")
                }
            }
            .navigationTitle("Restore \(item.itemKey)?")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Restore") {
                        WorkItemService.restoreFromArchive(item, context: modelContext)
                        dismiss()
                    }
                }
            }
        }
        .frame(minWidth: 420, minHeight: 420)
    }
}
