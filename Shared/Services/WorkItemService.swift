import Foundation
import SwiftData

/// Single place where work item mutations happen, so every change is recorded in the activity log.
@MainActor
enum WorkItemService {
    static var currentUser: String {
        let name = UserDefaults.standard.string(forKey: "kyjue.currentUser")?.trimmed ?? ""
        return name.isEmpty ? "You" : name
    }

    /// Plain-language reason a ticket cannot be created yet, or nil when it can.
    /// Acceptance criteria are required on every ticket type. The rule lives in WorkItemRules.missingForCreate.
    static func creationRefusal(type: WorkItemType, draft: WorkItemDraft) -> String? {
        let missing = WorkItemRules.missingForCreate(type: type, acceptanceCriteria: draft.acceptanceCriteria, parent: nil)
        guard missing.contains("Acceptance criteria") else { return nil }
        return "Add acceptance criteria before you create this \(type.description.lowercased()). Every ticket needs them."
    }

    /// Creates the ticket only when it passes `creationRefusal`. Returns nil, and creates nothing, otherwise.
    @discardableResult
    static func createItemIfValid(
        in project: Project,
        type: WorkItemType,
        summary: String,
        details: String = "",
        priority: WorkItemPriority = .medium,
        assignee: String = "",
        labels: [String] = [],
        dueDate: Date? = nil,
        parent: WorkItem? = nil,
        draft: WorkItemDraft = WorkItemDraft(),
        context: ModelContext
    ) -> WorkItem? {
        guard creationRefusal(type: type, draft: draft) == nil else { return nil }
        return createItem(
            in: project,
            type: type,
            summary: summary,
            details: details,
            priority: priority,
            assignee: assignee,
            labels: labels,
            dueDate: dueDate,
            parent: parent,
            draft: draft,
            context: context
        )
    }

    @discardableResult
    static func createItem(
        in project: Project,
        type: WorkItemType,
        summary: String,
        details: String = "",
        priority: WorkItemPriority = .medium,
        assignee: String = "",
        labels: [String] = [],
        dueDate: Date? = nil,
        parent: WorkItem? = nil,
        draft: WorkItemDraft = WorkItemDraft(),
        context: ModelContext
    ) -> WorkItem {
        let allocated = project.allocateItemNumber()
        let item = WorkItem(
            itemKey: allocated.itemKey,
            numericId: allocated.numericId,
            summary: summary,
            details: details,
            type: type,
            priority: priority,
            assignee: assignee,
            reporter: currentUser,
            creator: currentUser,
            labels: labels,
            dueDate: dueDate
        )
        context.insert(item)
        item.project = project
        item.parent = parent
        item.apply(draft)
        record(field: "Created", from: "", to: item.itemKey, on: item, context: context)
        return item
    }

    /// Generic field edit. Does nothing when the value is unchanged; otherwise records an activity entry.
    static func change<Value: Equatable>(
        _ item: WorkItem,
        _ keyPath: ReferenceWritableKeyPath<WorkItem, Value>,
        to newValue: Value,
        field: String,
        context: ModelContext,
        describe: (Value) -> String = { String(describing: $0) }
    ) {
        let oldValue = item[keyPath: keyPath]
        guard oldValue != newValue else { return }
        item[keyPath: keyPath] = newValue
        item.updatedAt = .now
        record(field: field, from: describe(oldValue), to: describe(newValue), on: item, context: context)
    }

    /// Saves long text after cleaning it. Returns false, and saves nothing, when it is over the limit.
    @discardableResult
    static func changeLongText(
        _ item: WorkItem,
        _ keyPath: ReferenceWritableKeyPath<WorkItem, String>,
        to newValue: String,
        field: String,
        context: ModelContext
    ) -> Bool {
        let cleaned = WorkItemRules.cleanLongText(newValue)
        guard WorkItemRules.fitsLongText(cleaned) else { return false }
        change(item, keyPath, to: cleaned, field: field, context: context) { value in
            if value.isEmpty { return "None" }
            if value.count <= 80 { return value }
            return "\(WorkItemRules.wordCount(value)) words"
        }
        return true
    }

    /// Saves the close statement: a short text saying how the ticket was closed. Returns false when it is over the limit.
    @discardableResult
    static func setCloseStatement(_ text: String, of item: WorkItem, context: ModelContext) -> Bool {
        changeLongText(item, \.closeStatement, to: text.trimmed, field: "Close statement", context: context)
    }

    /// Plain-language reason a move to `target` is refused when the close statement is empty.
    static func closeStatementMissingMessage(for item: WorkItem, target: WorkItemStatus = .done) -> String {
        "\(item.itemKey) can't move to \(target.description) yet. Add a close statement that says how it was closed."
    }

    /// Status changes also keep resolution in step: Done sets resolution, reopening clears it.
    /// Returns false, and changes nothing, when the move needs a close statement (Done, OBE, Canceled) and it is missing,
    /// or when Done would skip another required field.
    /// OBE and Canceled do not set resolution.
    @discardableResult
    static func changeStatus(of item: WorkItem, to newStatus: WorkItemStatus, context: ModelContext) -> Bool {
        let oldStatus = item.status
        guard oldStatus != newStatus else { return true }
        if !WorkItemRules.missingForDone(item, target: newStatus).isEmpty { return false }
        let oldResolution = item.resolution

        item.status = newStatus
        if newStatus == .done {
            item.resolution = .done
            item.resolutionDate = .now
        } else if oldStatus == .done {
            item.resolution = .none
            item.resolutionDate = nil
        }
        item.updatedAt = .now

        record(field: "Status", from: oldStatus.description, to: newStatus.description, on: item, context: context)
        if oldResolution != item.resolution {
            record(field: "Resolution", from: oldResolution.description, to: item.resolution.description, on: item, context: context)
        }
        return true
    }

    /// Sets the approver. Changing the approver clears an approval already given.
    static func setApprover(_ value: String, of item: WorkItem, context: ModelContext) {
        guard value != item.approver else { return }
        let hadApproval = item.approvedAt != nil
        change(item, \.approver, to: value, field: "Approver", context: context) { $0.isEmpty ? "None" : $0 }
        if hadApproval {
            item.approvedBy = ""
            item.approvedAt = nil
            record(field: "Approval", from: "Approved", to: "Cleared", on: item, context: context)
        }
    }

    /// Records approval. Only the named approver can approve. Returns false when not allowed.
    @discardableResult
    static func approve(_ item: WorkItem, context: ModelContext) -> Bool {
        guard item.approvedAt == nil, canApprove(item), !ApprovalQueueRules.isRejected(item) else { return false }
        item.approvedBy = currentUser
        item.approvedAt = .now
        item.updatedAt = .now
        record(field: "Approval", from: "Pending", to: "Approved by \(currentUser)", on: item, context: context)
        return true
    }

    /// Records a rejection by the named approver and returns the item to In Progress. Returns false when not allowed.
    @discardableResult
    static func reject(_ item: WorkItem, context: ModelContext) -> Bool {
        guard item.approvedAt == nil, canApprove(item), !ApprovalQueueRules.isRejected(item) else { return false }
        record(field: "Approval", from: "Pending", to: "Rejected by \(currentUser)", on: item, context: context)
        _ = changeStatus(of: item, to: .inProgress, context: context)
        return true
    }

    static func canApprove(_ item: WorkItem) -> Bool {
        let approver = item.approver.trimmed
        return !approver.isEmpty && currentUser.caseInsensitiveCompare(approver) == .orderedSame
    }

    /// Restores an archived item to the open lists. Its status is unchanged. If its sprint is closed,
    /// it leaves that sprint for the Backlog. Each step is written to the item's activity log.
    /// Not an undoable Change History entry: the history contract has no step that restores this flag.
    static func restoreFromArchive(_ item: WorkItem, context: ModelContext) {
        guard item.archived else { return }
        if ArchiveRestoreRules.clearsSprint(for: item) {
            SprintService.assign(item, to: nil, context: context)
        }
        change(item, \.archived, to: false, field: "Archived", context: context) { $0 ? "Archived" : "Active" }
    }

    /// Sets the parent: a Story or Task for a sub-task, an Epic for other child types.
    static func setParent(_ parent: WorkItem?, of item: WorkItem, context: ModelContext) {
        guard item.parent?.id != parent?.id else { return }
        let old = item.parent?.itemKey ?? "None"
        item.parent = parent
        item.updatedAt = .now
        record(field: "Parent", from: old, to: parent?.itemKey ?? "None", on: item, context: context)
    }

    /// Posts a comment after cleaning it. A comment over the word limit is refused and not saved.
    /// Ask an agent: saved as a comment addressed to the agent, and logged in the history.
    @discardableResult
    static func askAgent(_ text: String, agent: String, of item: WorkItem, context: ModelContext) -> Bool {
        guard let body = AgentQuestionRules.questionBody(text, agent: agent) else { return false }
        let comment = ItemComment(body: body, author: currentUser)
        context.insert(comment)
        comment.item = item
        record(field: "Question", from: "", to: "Asked @\(agent)", on: item, context: context)
        return true
    }

    /// An agent's answer, saved as a comment from that agent.
    @discardableResult
    static func postAgentReply(_ text: String, from agent: String, on item: WorkItem, context: ModelContext) -> Bool {
        guard let body = AgentQuestionRules.replyBody(text) else { return false }
        let comment = ItemComment(body: body, author: agent)
        context.insert(comment)
        comment.item = item
        return true
    }

    static func addComment(_ body: String, to item: WorkItem, context: ModelContext) {
        let text = WorkItemRules.cleanLongText(body).trimmed
        guard !text.isEmpty, WorkItemRules.fitsLongText(text) else { return }
        let comment = ItemComment(body: text, author: currentUser)
        context.insert(comment)
        comment.item = item
    }

    static func record(field: String, from oldValue: String, to newValue: String, on item: WorkItem, context: ModelContext) {
        let entry = ActivityLog(field: field, oldValue: oldValue, newValue: newValue, author: currentUser)
        context.insert(entry)
        entry.item = item
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
