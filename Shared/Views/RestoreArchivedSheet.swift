import SwiftUI

/// A restore that found archived or OBE or Canceled items waits for this prompt. Nothing is restored until the user chooses.
struct ArchivedRestorePrompt: Identifiable {
    let url: URL
    let counts: ArchivedAndClosedCount
    let keepNames: Bool

    var id: URL { url }
}

/// Asked before a restore that holds archived or OBE or Canceled items. The chosen option goes back to the caller,
/// which passes it to `BackupService.restore` in `RestoreOptions.archivedAndClosedItems`.
struct RestoreArchivedSheet: View {
    @Environment(\.dismiss) private var dismiss
    let fileName: String
    let counts: ArchivedAndClosedCount
    let onChoose: (ArchivedAndClosedChoice) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("What the backup holds") {
                    Text("\(fileName) holds \(itemCountText(counts.total)).")
                    Text("\(counts.archived) archived. \(counts.closed) OBE or Canceled, not archived.")
                }
                Section("Pros") {
                    Text("They come back and stay available.")
                    Text("Restored as archived, they stay hidden. They appear in the Administrator panel's Archived section, where each one can be restored.")
                }
                Section("Cons") {
                    Text("They add to the list and sprint counts unless they are hidden.")
                    Text("Archived items past their expiry date are skipped. They are not restored, so they are not deleted at once. The restore summary shows how many were skipped.")
                    Text("Restored archived items that have not expired are permanently deleted when their expiry date passes. The check runs when the Mac app starts and when the Administrator panel opens.")
                }
                Section {
                    Button("Restore as archived") { choose(.restoreAsArchived) }
                        .keyboardShortcut(.defaultAction)
                    Button("Skip them") { choose(.skip) }
                } footer: {
                    Text("Restore as archived is the default. Skip them leaves these items out of the restore. Expired items are skipped with either choice. Cancel restores nothing.")
                }
            }
            .navigationTitle("Restore archived and closed items?")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
            }
        }
        .frame(minWidth: 420, minHeight: 420)
    }

    private func choose(_ choice: ArchivedAndClosedChoice) {
        onChoose(choice)
        dismiss()
    }

    private func itemCountText(_ count: Int) -> String {
        "\(count) archived or closed item\(count == 1 ? "" : "s")"
    }
}
