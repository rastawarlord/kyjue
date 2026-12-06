import Foundation

/// The approval queue: Change Requests that name an approver and are not yet approved or done.
enum ApprovalQueueRules {
    static func pending(in items: [WorkItem]) -> [WorkItem] {
        items
            .filter { item in
                item.type == .changeRequest
                    && !item.approver.trimmed.isEmpty
                    && item.approvedAt == nil
                    && item.status != .done
            }
            .sorted { $0.updatedAt > $1.updatedAt }
    }
}
