import Foundation
import SwiftData

@Model
final class WorkItem {
    @Attribute(.unique) var id: UUID
    var itemKey: String
    var numericId: Int
    var summary: String
    /// Markdown body.
    var details: String
    var type: WorkItemType
    var status: WorkItemStatus
    var priority: WorkItemPriority
    var resolution: WorkItemResolution
    var resolutionDate: Date?
    var environment: String
    var securityLevel: String
    var labels: [String]
    var assignee: String
    var reporter: String
    var creator: String
    var watchers: [String]
    var voterCount: Int
    var sortOrder: Double
    var createdAt: Date
    var updatedAt: Date
    var dueDate: Date?
    /// Planned schedule used by the timeline.
    var targetStart: Date? = nil
    var targetEnd: Date? = nil

    // Type-specific fields. Each is used only by the types named in docs/ticket-types.md.
    /// Epic: goal.
    var goal = ""
    /// Story: "As a… I want… so that…".
    var userStory = ""
    /// Required on every ticket at creation.
    var acceptanceCriteria = ""
    /// Required before a ticket moves to Done: a short text saying how it was closed.
    /// The default keeps an existing store readable (lightweight migration).
    var closeStatement: String = ""
    /// Set when the item's sprint closes and the item is Done, OBE or Canceled. Archived items are hidden from default lists.
    /// The default keeps an existing store readable (lightweight migration).
    var archived: Bool = false
    /// Story only.
    var storyPoints: Int? = nil
    /// Task and Sub-task only.
    var hoursEstimate: Double? = nil
    /// Bug.
    var stepsToReproduce = ""
    var expectedResult = ""
    var actualResult = ""
    var affectedVersion = ""
    var severity: BugSeverity? = nil
    /// Change Request.
    var changeReason = ""
    var changeImpact = ""
    var changeRisk = ""
    var rollbackPlan = ""
    var approver = ""
    var approvedBy = ""
    var approvedAt: Date? = nil
    var plannedDate: Date? = nil
    /// Job.
    var schedule = ""
    var inputsOutputs = ""
    var runbookLink = ""

    var project: Project?
    var parent: WorkItem?
    var sprint: Sprint?

    @Relationship(deleteRule: .cascade, inverse: \WorkItem.parent)
    var children: [WorkItem] = []

    @Relationship(deleteRule: .cascade, inverse: \ItemComment.item)
    var comments: [ItemComment] = []

    @Relationship(deleteRule: .cascade, inverse: \ActivityLog.item)
    var activityLogs: [ActivityLog] = []

    @Relationship(deleteRule: .cascade, inverse: \WorkItemLink.source)
    var outgoingLinks: [WorkItemLink] = []

    @Relationship(deleteRule: .cascade, inverse: \WorkItemLink.target)
    var incomingLinks: [WorkItemLink] = []

    /// Time logged against this item, in seconds. Kept in step with `workLogs` by WorkLogService.
    var loggedSeconds: Int = 0

    @Relationship(deleteRule: .cascade, inverse: \WorkLogEntry.item)
    var workLogs: [WorkLogEntry] = []

    @Relationship(deleteRule: .cascade, inverse: \CustomFieldValue.item)
    var customFieldValues: [CustomFieldValue] = []

    init(
        itemKey: String,
        numericId: Int,
        summary: String,
        details: String = "",
        type: WorkItemType = .task,
        status: WorkItemStatus = .todo,
        priority: WorkItemPriority = .medium,
        assignee: String = "",
        reporter: String = "",
        creator: String = "",
        labels: [String] = [],
        dueDate: Date? = nil
    ) {
        let now = Date.now
        self.id = UUID()
        self.itemKey = itemKey
        self.numericId = numericId
        self.summary = summary
        self.details = details
        self.type = type
        self.status = status
        self.priority = priority
        self.resolution = .none
        self.resolutionDate = nil
        self.environment = ""
        self.securityLevel = ""
        self.labels = labels
        self.assignee = assignee
        self.reporter = reporter
        self.creator = creator
        self.watchers = []
        self.voterCount = 0
        self.sortOrder = Double(numericId)
        self.createdAt = now
        self.updatedAt = now
        self.dueDate = dueDate
    }

    /// Copies the type-specific values entered on the create form.
    func apply(_ draft: WorkItemDraft) {
        goal = draft.goal
        targetStart = draft.targetStart
        targetEnd = draft.targetEnd
        environment = draft.environment
        userStory = draft.userStory
        acceptanceCriteria = draft.acceptanceCriteria
        storyPoints = draft.storyPoints
        hoursEstimate = draft.hoursEstimate
        stepsToReproduce = draft.stepsToReproduce
        expectedResult = draft.expectedResult
        actualResult = draft.actualResult
        affectedVersion = draft.affectedVersion
        severity = draft.severity
        changeReason = draft.changeReason
        changeImpact = draft.changeImpact
        changeRisk = draft.changeRisk
        rollbackPlan = draft.rollbackPlan
        approver = draft.approver
        plannedDate = draft.plannedDate
        schedule = draft.schedule
        inputsOutputs = draft.inputsOutputs
        runbookLink = draft.runbookLink
    }

    /// Derived from `status`, so the two can never disagree.
    var statusCategory: StatusCategory { status.category }

    /// The hours estimate in seconds. Only Task and Sub-task carry one.
    var originalEstimateSeconds: Int? {
        hoursEstimate.map { Int(($0 * 3600).rounded()) }
    }

    /// Estimate left after logged time, never below zero.
    var remainingEstimateSeconds: Int? {
        originalEstimateSeconds.map { max(0, $0 - loggedSeconds) }
    }

    /// Done / total counts across direct children (sub-tasks or child items).
    var childProgress: (done: Int, total: Int) {
        (children.filter { $0.status == .done }.count, children.count)
    }

    /// Archived items are hidden on every screen that lists or counts work (owner decision, 2026-12-06).
    /// OBE and Canceled items are hidden everywhere too, except on the current (active) sprint's board
    /// when the user turns on "Show OBE and Canceled" (owner decision, 2026-12-06).
    /// Use `visible(_:showingOBEAndCanceled:)` for any list, count, chart, or picker built from `project.items` or `sprint.items`.
    static func isVisible(_ item: WorkItem, showingOBEAndCanceled: Bool = false) -> Bool {
        if item.archived { return false }
        guard item.status == .obe || item.status == .canceled else { return true }
        return showingOBEAndCanceled && item.sprint?.state == .active
    }

    static func visible(_ items: [WorkItem], showingOBEAndCanceled: Bool = false) -> [WorkItem] {
        items.filter { WorkItem.isVisible($0, showingOBEAndCanceled: showingOBEAndCanceled) }
    }
}
