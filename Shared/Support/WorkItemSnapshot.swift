import Foundation
import SwiftData

/// What a deleted work item needs to come back: the deleted items and all their children, with their
/// comments, activity entries, links, work log entries and custom field values.
///
/// It is taken before the delete (`capture`) and rebuilt by `ChangeHistory.undo` (`checkCanRestore`, `restore`).
/// Every field is a plain value, so the snapshot can be written to change-history.json.
struct WorkItemSnapshot: Codable, Equatable {
    /// One work item. `parentID`, `projectID` and `sprintID` point at existing rows; they are looked up again on restore.
    struct Item: Codable, Equatable {
        let id: UUID
        let parentID: UUID?
        let projectID: UUID?
        let sprintID: UUID?
        let itemKey: String
        let numericId: Int
        let summary: String
        let details: String
        let type: WorkItemType
        let status: WorkItemStatus
        let priority: WorkItemPriority
        let resolution: WorkItemResolution
        let resolutionDate: Date?
        let environment: String
        let securityLevel: String
        let labels: [String]
        let assignee: String
        let reporter: String
        let creator: String
        let watchers: [String]
        let voterCount: Int
        let sortOrder: Double
        let createdAt: Date
        let updatedAt: Date
        let dueDate: Date?
        let targetStart: Date?
        let targetEnd: Date?
        let goal: String
        let userStory: String
        let acceptanceCriteria: String
        let storyPoints: Int?
        let hoursEstimate: Double?
        let stepsToReproduce: String
        let expectedResult: String
        let actualResult: String
        let affectedVersion: String
        let severity: BugSeverity?
        let changeReason: String
        let changeImpact: String
        let changeRisk: String
        let rollbackPlan: String
        let approver: String
        let approvedBy: String
        let approvedAt: Date?
        let plannedDate: Date?
        let schedule: String
        let inputsOutputs: String
        let runbookLink: String
        let loggedSeconds: Int

        @MainActor
        init(capturing item: WorkItem) {
            id = item.id
            parentID = item.parent?.id
            projectID = item.project?.id
            sprintID = item.sprint?.id
            itemKey = item.itemKey
            numericId = item.numericId
            summary = item.summary
            details = item.details
            type = item.type
            status = item.status
            priority = item.priority
            resolution = item.resolution
            resolutionDate = item.resolutionDate
            environment = item.environment
            securityLevel = item.securityLevel
            labels = item.labels
            assignee = item.assignee
            reporter = item.reporter
            creator = item.creator
            watchers = item.watchers
            voterCount = item.voterCount
            sortOrder = item.sortOrder
            createdAt = item.createdAt
            updatedAt = item.updatedAt
            dueDate = item.dueDate
            targetStart = item.targetStart
            targetEnd = item.targetEnd
            goal = item.goal
            userStory = item.userStory
            acceptanceCriteria = item.acceptanceCriteria
            storyPoints = item.storyPoints
            hoursEstimate = item.hoursEstimate
            stepsToReproduce = item.stepsToReproduce
            expectedResult = item.expectedResult
            actualResult = item.actualResult
            affectedVersion = item.affectedVersion
            severity = item.severity
            changeReason = item.changeReason
            changeImpact = item.changeImpact
            changeRisk = item.changeRisk
            rollbackPlan = item.rollbackPlan
            approver = item.approver
            approvedBy = item.approvedBy
            approvedAt = item.approvedAt
            plannedDate = item.plannedDate
            schedule = item.schedule
            inputsOutputs = item.inputsOutputs
            runbookLink = item.runbookLink
            loggedSeconds = item.loggedSeconds
        }

        /// Copies every saved value onto `item`. The caller sets the relationships (project, sprint, parent).
        @MainActor
        func apply(to item: WorkItem) {
            item.id = id
            item.itemKey = itemKey
            item.numericId = numericId
            item.summary = summary
            item.details = details
            item.type = type
            item.status = status
            item.priority = priority
            item.resolution = resolution
            item.resolutionDate = resolutionDate
            item.environment = environment
            item.securityLevel = securityLevel
            item.labels = labels
            item.assignee = assignee
            item.reporter = reporter
            item.creator = creator
            item.watchers = watchers
            item.voterCount = voterCount
            item.sortOrder = sortOrder
            item.createdAt = createdAt
            item.updatedAt = updatedAt
            item.dueDate = dueDate
            item.targetStart = targetStart
            item.targetEnd = targetEnd
            item.goal = goal
            item.userStory = userStory
            item.acceptanceCriteria = acceptanceCriteria
            item.storyPoints = storyPoints
            item.hoursEstimate = hoursEstimate
            item.stepsToReproduce = stepsToReproduce
            item.expectedResult = expectedResult
            item.actualResult = actualResult
            item.affectedVersion = affectedVersion
            item.severity = severity
            item.changeReason = changeReason
            item.changeImpact = changeImpact
            item.changeRisk = changeRisk
            item.rollbackPlan = rollbackPlan
            item.approver = approver
            item.approvedBy = approvedBy
            item.approvedAt = approvedAt
            item.plannedDate = plannedDate
            item.schedule = schedule
            item.inputsOutputs = inputsOutputs
            item.runbookLink = runbookLink
            item.loggedSeconds = loggedSeconds
        }
    }

    struct Comment: Codable, Equatable {
        let id: UUID
        let itemID: UUID
        let body: String
        let author: String
        let createdAt: Date
    }

    struct Activity: Codable, Equatable {
        let id: UUID
        let itemID: UUID
        let field: String
        let oldValue: String
        let newValue: String
        let author: String
        let timestamp: Date
    }

    /// A link is restored only when both ends exist. An end that was deleted later is skipped.
    struct Link: Codable, Equatable {
        let id: UUID
        let type: WorkItemLinkType
        let createdAt: Date
        let sourceID: UUID?
        let targetID: UUID?
    }

    struct WorkLog: Codable, Equatable {
        let id: UUID
        let itemID: UUID
        let timeSpentSeconds: Int
        let note: String
        let author: String
        let loggedAt: Date
    }

    /// A custom field value. It is restored only when its field definition still exists.
    struct CustomValue: Codable, Equatable {
        let id: UUID
        let itemID: UUID
        let definitionID: UUID
        let text: String
    }

    let items: [Item]
    let comments: [Comment]
    let activityLogs: [Activity]
    let links: [Link]
    let workLogs: [WorkLog]
    let customValues: [CustomValue]
}

// MARK: - Capture

extension WorkItemSnapshot {
    /// Captures `roots` and everything under them. Call this before the items are deleted.
    /// Pass only the items the person chose; a child of another chosen item is captured through its parent.
    @MainActor
    static func capture(_ roots: [WorkItem]) -> WorkItemSnapshot {
        var seen = Set<UUID>()
        var subtree: [WorkItem] = []
        func collect(_ item: WorkItem) {
            guard seen.insert(item.id).inserted else { return }
            subtree.append(item)
            item.children.forEach(collect)
        }
        roots.forEach(collect)

        var linkIDs = Set<UUID>()
        var links: [Link] = []
        var comments: [Comment] = []
        var activityLogs: [Activity] = []
        var workLogs: [WorkLog] = []
        var customValues: [CustomValue] = []
        for item in subtree {
            for link in item.outgoingLinks + item.incomingLinks {
                if linkIDs.insert(link.id).inserted {
                    links.append(Link(
                        id: link.id,
                        type: link.type,
                        createdAt: link.createdAt,
                        sourceID: link.source?.id,
                        targetID: link.target?.id
                    ))
                }
            }
            comments += item.comments.map {
                Comment(id: $0.id, itemID: item.id, body: $0.body, author: $0.author, createdAt: $0.createdAt)
            }
            activityLogs += item.activityLogs.map {
                Activity(id: $0.id, itemID: item.id, field: $0.field, oldValue: $0.oldValue, newValue: $0.newValue, author: $0.author, timestamp: $0.timestamp)
            }
            workLogs += item.workLogs.map {
                WorkLog(id: $0.id, itemID: item.id, timeSpentSeconds: $0.timeSpentSeconds, note: $0.note, author: $0.author, loggedAt: $0.loggedAt)
            }
            // A value whose field definition is gone cannot be restored, so it is not captured.
            for value in item.customFieldValues {
                if let definition = value.definition {
                    customValues.append(CustomValue(id: value.id, itemID: item.id, definitionID: definition.id, text: value.text))
                }
            }
        }

        return WorkItemSnapshot(
            items: subtree.map { Item(capturing: $0) },
            comments: comments,
            activityLogs: activityLogs,
            links: links,
            workLogs: workLogs,
            customValues: customValues
        )
    }
}

// MARK: - Restore

extension WorkItemSnapshot {
    /// Checks that `restore(into:)` can succeed in `context`. Changes nothing.
    /// Refuses when an item is already present (it was not really deleted) or its project no longer exists.
    @MainActor
    func checkCanRestore(in context: ModelContext) throws {
        for record in items {
            if try Self.fetchItem(record.id, in: context) != nil {
                throw ChangeHistoryError.workItemAlreadyExists(record.id)
            }
            guard let projectID = record.projectID else {
                throw ChangeHistoryError.snapshotRestoreFailed
            }
            guard try Self.fetchProject(projectID, in: context) != nil else {
                throw ChangeHistoryError.projectNotFound(projectID)
            }
        }
    }

    /// Rebuilds every item, comment, activity entry, link, work log entry and custom field value in `context`.
    /// Returns the restored work items (the roots of the rebuilt trees). If anything fails, the objects this call
    /// inserted are removed again before the error is thrown. Call `checkCanRestore(in:)` first.
    @MainActor
    func restore(into context: ModelContext) throws -> [WorkItem] {
        var inserted: [WorkItem] = []
        do {
            var built: [UUID: WorkItem] = [:]
            for record in items {
                let item = WorkItem(itemKey: record.itemKey, numericId: record.numericId, summary: record.summary)
                record.apply(to: item)
                context.insert(item)
                inserted.append(item)
                built[record.id] = item
                item.project = try Self.fetchProject(record.projectID, in: context)
                item.sprint = try Self.fetchSprint(record.sprintID, in: context)
            }

            for record in items {
                guard let item = built[record.id], let parentID = record.parentID else { continue }
                item.parent = try built[parentID] ?? Self.fetchItem(parentID, in: context)
            }

            for record in comments {
                guard let item = built[record.itemID] else { continue }
                let comment = ItemComment(body: record.body, author: record.author)
                comment.id = record.id
                comment.createdAt = record.createdAt
                comment.item = item
                context.insert(comment)
            }

            for record in activityLogs {
                guard let item = built[record.itemID] else { continue }
                let entry = ActivityLog(field: record.field, oldValue: record.oldValue, newValue: record.newValue, author: record.author)
                entry.id = record.id
                entry.timestamp = record.timestamp
                entry.item = item
                context.insert(entry)
            }

            for record in workLogs {
                guard let item = built[record.itemID] else { continue }
                let entry = WorkLogEntry(timeSpentSeconds: record.timeSpentSeconds, note: record.note, author: record.author, loggedAt: record.loggedAt)
                entry.id = record.id
                entry.item = item
                context.insert(entry)
            }

            for record in customValues {
                guard let item = built[record.itemID],
                      let definition = try Self.fetchDefinition(record.definitionID, in: context) else { continue }
                let value = CustomFieldValue(definition: definition, item: item, text: record.text)
                value.id = record.id
                context.insert(value)
            }

            func resolve(_ id: UUID?) throws -> WorkItem? {
                guard let id else { return nil }
                if let item = built[id] { return item }
                return try Self.fetchItem(id, in: context)
            }
            for record in links {
                // A link needs both ends. If an end was deleted later, the link is not restored.
                guard let source = try resolve(record.sourceID),
                      let target = try resolve(record.targetID) else { continue }
                let link = WorkItemLink(type: record.type, source: source, target: target)
                link.id = record.id
                link.createdAt = record.createdAt
                context.insert(link)
            }
            return inserted
        } catch {
            Self.discard(inserted, in: context)
            throw ChangeHistoryError.snapshotRestoreFailed
        }
    }

    /// Removes work items that were inserted but not kept. Their comments, activity, links, work logs
    /// and custom values go with them, because the delete rules cascade from the item.
    @MainActor
    static func discard(_ items: [WorkItem], in context: ModelContext) {
        for item in items {
            context.delete(item)
        }
    }

    // MARK: Lookups

    @MainActor
    private static func fetchItem(_ id: UUID, in context: ModelContext) throws -> WorkItem? {
        try context.fetch(FetchDescriptor<WorkItem>(predicate: #Predicate { $0.id == id })).first
    }

    @MainActor
    private static func fetchProject(_ id: UUID?, in context: ModelContext) throws -> Project? {
        guard let id else { return nil }
        return try context.fetch(FetchDescriptor<Project>(predicate: #Predicate { $0.id == id })).first
    }

    @MainActor
    private static func fetchSprint(_ id: UUID?, in context: ModelContext) throws -> Sprint? {
        guard let id else { return nil }
        return try context.fetch(FetchDescriptor<Sprint>(predicate: #Predicate { $0.id == id })).first
    }

    @MainActor
    private static func fetchDefinition(_ id: UUID, in context: ModelContext) throws -> CustomFieldDefinition? {
        try context.fetch(FetchDescriptor<CustomFieldDefinition>(predicate: #Predicate { $0.id == id })).first
    }
}
