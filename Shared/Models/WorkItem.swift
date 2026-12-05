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

    /// Derived from `status`, so the two can never disagree.
    var statusCategory: StatusCategory { status.category }

    /// Done / total counts across direct children (sub-tasks or child items).
    var childProgress: (done: Int, total: Int) {
        (children.filter { $0.status == .done }.count, children.count)
    }
}
