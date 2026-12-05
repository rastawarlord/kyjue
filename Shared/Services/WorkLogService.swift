import Foundation
import SwiftData

/// Logs time against Task and Sub-task items, and rolls estimates up through child items.
/// Only Task and Sub-task carry an hours estimate, so only they accept logged time.
@MainActor
enum WorkLogService {
    static func canLogTime(on item: WorkItem) -> Bool {
        item.type == .task || item.type == .subtask
    }

    /// Adds a block of time. Returns false when the item cannot take time or the amount is not positive.
    @discardableResult
    static func log(seconds: Int, note: String, on item: WorkItem, context: ModelContext, now: Date = .now) -> Bool {
        guard canLogTime(on: item), seconds > 0 else { return false }
        let entry = WorkLogEntry(
            timeSpentSeconds: seconds,
            note: note.trimmed,
            author: WorkItemService.currentUser,
            loggedAt: now
        )
        context.insert(entry)
        entry.item = item
        let before = item.remainingEstimateSeconds
        item.loggedSeconds += seconds
        item.updatedAt = now
        WorkItemService.record(
            field: "Time Logged",
            from: format(before),
            to: format(item.remainingEstimateSeconds),
            on: item,
            context: context
        )
        return true
    }

    /// Estimate and remaining time for an item and every Task or Sub-task below it.
    static func rollup(of item: WorkItem) -> (original: Int, remaining: Int) {
        var original = 0
        var remaining = 0
        for descendant in descendants(of: item) where canLogTime(on: descendant) {
            original += descendant.originalEstimateSeconds ?? 0
            remaining += descendant.remainingEstimateSeconds ?? 0
        }
        return (original, remaining)
    }

    /// "2h 30m", or "None" when there is no estimate.
    static func format(_ seconds: Int?) -> String {
        guard let seconds else { return "None" }
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        if hours == 0 && minutes == 0 { return "0m" }
        if hours == 0 { return "\(minutes)m" }
        if minutes == 0 { return "\(hours)h" }
        return "\(hours)h \(minutes)m"
    }

    private static func descendants(of item: WorkItem) -> [WorkItem] {
        item.children.flatMap { [$0] + descendants(of: $0) }
    }
}
