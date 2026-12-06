import Foundation

/// Rules for "Restore from archive" (owner decision, 2026-12-06).
/// - An archived item goes back to the open Backlog or to its sprint.
/// - If its sprint is closed, the closed plan is not reopened, so the item leaves that sprint and goes to the Backlog.
/// - Its status does not change. A Done item stays Done until someone changes it.
enum ArchiveRestoreRules {
    /// True when restoring the item removes it from a closed sprint.
    static func clearsSprint(for item: WorkItem) -> Bool {
        item.sprint?.state == .closed
    }

    /// Plain-language destination for the warning sheet.
    static func destinationText(for item: WorkItem) -> String {
        guard let sprint = item.sprint else {
            return "The open Backlog. The item has no sprint."
        }
        if clearsSprint(for: item) {
            return "The open Backlog. Its sprint \"\(sprint.name)\" is closed, so the item is removed from that sprint."
        }
        return "Its sprint \"\(sprint.name)\" (\(sprint.state.description)). The item stays in that sprint."
    }
}
