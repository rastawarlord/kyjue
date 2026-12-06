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
        // Every ticket needs acceptance criteria (owner decision, 2026-12-06).
        if acceptanceCriteria.trimmed.isEmpty {
            missing.append("Acceptance criteria")
        }
        if type == .subtask, !isValidSubtaskParent(parent) {
            missing.append("Parent Story or Task")
        }
        return missing
    }

    /// Names of required fields that are still empty when a ticket is moved to `target` (default Done).
    /// Every Done, OBE or Canceled ticket needs a close statement that says how it was closed (owner decision, 2026-12-06).
    /// Story acceptance criteria and Change Request approval are checked only for Done.
    static func missingForDone(_ item: WorkItem, target: WorkItemStatus = .done) -> [String] {
        var missing: [String] = []
        if target == .done, item.type == .story, item.acceptanceCriteria.trimmed.isEmpty {
            missing.append("Acceptance criteria")
        }
        if target.requiresCloseStatement, item.closeStatement.trimmed.isEmpty {
            missing.append("Close statement")
        }
        if target == .done, item.type == .changeRequest, item.project?.requiresChangeRequestApproval == true {
            if item.approver.trimmed.isEmpty { missing.append("Approver") }
            if item.approvedAt == nil { missing.append("Approval") }
        }
        return missing
    }

    /// Message shown when a move to `target` (default Done) is refused.
    static func doneBlockedMessage(for item: WorkItem, target: WorkItemStatus = .done) -> String {
        "\(item.itemKey) can't move to \(target.description) yet. Add: \(missingForDone(item, target: target).joined(separator: ", "))."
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
