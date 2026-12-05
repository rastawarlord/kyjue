import Foundation

/// Rules from docs/ticket-types.md. Pure functions, so they can be checked without a store.
enum WorkItemRules {
    /// Longest allowed value for editable long text (description, acceptance criteria).
    static let longTextLimit = 10_000

    /// A sub-task may only belong to a Story or a Task.
    static let subtaskParentTypes: Set<WorkItemType> = [.story, .task]

    /// These types may belong to an Epic.
    static let epicChildTypes: Set<WorkItemType> = [.story, .task, .bug, .changeRequest, .job]

    /// Names of required fields that are still empty when a ticket is created.
    static func missingForCreate(type: WorkItemType, acceptanceCriteria: String, parent: WorkItem?) -> [String] {
        var missing: [String] = []
        if type == .story, acceptanceCriteria.trimmed.isEmpty {
            missing.append("Acceptance criteria")
        }
        if type == .subtask, !isValidSubtaskParent(parent) {
            missing.append("Parent Story or Task")
        }
        return missing
    }

    /// Names of required fields that are still empty when a ticket is moved to Done.
    static func missingForDone(_ item: WorkItem) -> [String] {
        switch item.type {
        case .story:
            return item.acceptanceCriteria.trimmed.isEmpty ? ["Acceptance criteria"] : []
        case .changeRequest where item.project?.requiresChangeRequestApproval == true:
            var missing: [String] = []
            if item.approver.trimmed.isEmpty { missing.append("Approver") }
            if item.approvedAt == nil { missing.append("Approval") }
            return missing
        default:
            return []
        }
    }

    /// Message shown when a move to Done is refused.
    static func doneBlockedMessage(for item: WorkItem) -> String {
        "\(item.itemKey) can't move to Done yet. Add: \(missingForDone(item).joined(separator: ", "))."
    }

    static func isValidSubtaskParent(_ parent: WorkItem?) -> Bool {
        guard let parent else { return false }
        return subtaskParentTypes.contains(parent.type)
    }

    /// Long text fits when it is within the limit.
    static func fitsLongText(_ text: String) -> Bool {
        text.count <= longTextLimit
    }
}
