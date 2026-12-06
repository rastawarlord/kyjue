import Foundation

/// The approval queue: Change Requests that name an approver and are not yet approved or done.
/// A rejected request leaves the queue until it is changed; its latest decision is the rejection.
enum ApprovalQueueRules {
    static func pending(in items: [WorkItem]) -> [WorkItem] {
        items
            .filter { item in
                item.type == .changeRequest
                    && !item.approver.trimmed.isEmpty
                    && item.approvedAt == nil
                    && item.status != .done
                    && !isRejected(item)
            }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    /// True when the newest approval entry in the activity log is a rejection.
    static func isRejected(_ item: WorkItem) -> Bool {
        let decisions = item.activityLogs.filter { $0.field == "Approval" }
        guard let latest = decisions.max(by: { $0.timestamp < $1.timestamp }) else { return false }
        return latest.newValue.hasPrefix("Rejected")
    }
}
