import Foundation

/// Retention for archived items (owner decision, 2026-12-06).
/// - An archived item is kept only until its Program Increment (PI) ends, and never more than 90 days after its sprint closes.
/// - At expiry it is permanently deleted, with its children, comments, activity, links, work logs, and custom field values. This cannot be undone.
/// - The sprint rule uses `Sprint.closedAt`. A sprint closed before that field existed falls back to `Sprint.endDate`.
/// - An archived item with no sprint has no close date, so it never expires.
enum ArchiveRetentionRules {
    static let retentionDays = 90

    /// Shown in the Administrator panel before any expiry happens.
    static let permanentWarning = """
    Expired archived items are permanently deleted, together with their child items, comments, activity, links, \
    work logs, and custom field values. This cannot be undone, and Change History cannot bring them back. \
    Only an older backup file that still holds the item can bring it back.
    """

    /// The expiry date for an item, or nil when the item has no sprint.
    static func expiryDate(for item: WorkItem, calendar: Calendar = .current) -> Date? {
        expiryDate(sprintEnd: item.sprint?.closedAt ?? item.sprint?.endDate, piEnd: item.sprint?.program?.endDate, calendar: calendar)
    }

    /// The earlier of the PI end and the sprint end plus 90 days. With no PI, only the sprint rule applies.
    static func expiryDate(sprintEnd: Date?, piEnd: Date?, calendar: Calendar = .current) -> Date? {
        guard let sprintEnd, let sprintRule = calendar.date(byAdding: .day, value: retentionDays, to: sprintEnd) else {
            return nil
        }
        guard let piEnd else { return sprintRule }
        return min(sprintRule, piEnd)
    }

    /// True when the item is archived and its expiry date has arrived.
    static func isExpired(_ item: WorkItem, now: Date = .now) -> Bool {
        guard item.archived, let expiry = expiryDate(for: item) else { return false }
        return now >= expiry
    }

    /// Plain-language expiry line for the Administrator panel.
    static func expiryText(for item: WorkItem) -> String {
        guard let expiry = expiryDate(for: item) else {
            return "No expiry: the item has no sprint, so it is never deleted automatically."
        }
        return "Expires \(expiry.formatted(date: .abbreviated, time: .omitted)). Then it is permanently deleted."
    }
}
