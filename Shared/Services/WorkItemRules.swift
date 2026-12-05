import Foundation

/// Rules from docs/ticket-types.md. Pure functions, so they can be checked without a store.
enum WorkItemRules {
    /// Most words allowed in editable long text (description, goal, user story, acceptance criteria, comments).
    static let longTextWordLimit = 15_000

    /// Hard cap on characters, so a long text cannot grow without bound even with very long words.
    static let longTextCharacterCap = 200_000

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

    /// Words in a text, split on any whitespace.
    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace).count
    }

    /// Long text fits when it is within both the word limit and the character cap.
    static func fitsLongText(_ text: String) -> Bool {
        text.count <= longTextCharacterCap && wordCount(text) <= longTextWordLimit
    }

    /// Removes control characters, keeping line breaks and tabs. Markdown needs them, and nothing else.
    static func cleanLongText(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: text.unicodeScalars.filter { scalar in
            scalar == "\n" || scalar == "\t" || !CharacterSet.controlCharacters.contains(scalar)
        })
        return String(scalars)
    }
}
