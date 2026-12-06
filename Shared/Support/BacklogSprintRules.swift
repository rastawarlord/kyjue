import Foundation

/// Backlog-to-sprint: which items can move into the active sprint from the phone.
enum BacklogSprintRules {
    /// The sprint an item would move into, or nil when there is no active sprint or the item is already in it.
    static func targetSprint(for item: WorkItem, active: Sprint?) -> Sprint? {
        guard let active, item.sprint?.id != active.id else { return nil }
        return active
    }
}
