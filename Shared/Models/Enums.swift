import Foundation

enum WorkItemType: String, Codable, CaseIterable, Identifiable, Sendable, CustomStringConvertible {
    case epic, story, task, bug, subtask, changeRequest, job

    var id: String { rawValue }

    var description: String {
        switch self {
        case .epic: "Epic"
        case .story: "Story"
        case .task: "Task"
        case .bug: "Bug"
        case .subtask: "Sub-task"
        case .changeRequest: "Change Request"
        case .job: "Job"
        }
    }

    var symbolName: String {
        switch self {
        case .epic: "bolt.fill"
        case .story: "book.fill"
        case .task: "checkmark.square.fill"
        case .bug: "ladybug.fill"
        case .subtask: "arrow.turn.down.right"
        case .changeRequest: "arrow.triangle.2.circlepath"
        case .job: "gearshape.fill"
        }
    }
}

enum StatusCategory: String, Codable, CaseIterable, Sendable, CustomStringConvertible {
    case toDo, inProgress, done
    /// Overcome By Events: kept and visible, but neither open work nor Done.
    case obe
    /// Canceled: kept and visible, never open.
    case closed

    var description: String {
        switch self {
        case .toDo: "To Do"
        case .inProgress: "In Progress"
        case .done: "Done"
        case .obe: "OBE"
        case .closed: "Closed"
        }
    }

    /// Only To Do and In Progress are open work. Done, OBE and Closed are not open tickets (owner decision, 2026-12-06).
    var isOpen: Bool {
        switch self {
        case .toDo, .inProgress: true
        case .done, .obe, .closed: false
        }
    }
}

enum WorkItemStatus: String, Codable, CaseIterable, Identifiable, Sendable, CustomStringConvertible {
    case todo, blocked, inProgress, review, done
    /// Overcome By Events: the ticket is kept, but events after its creation made it irrelevant.
    /// It is not Done and is not deleted.
    case obe
    /// Canceled: the ticket is kept and visible, but it will not be worked on. Never open.
    case canceled

    var id: String { rawValue }

    var description: String {
        switch self {
        case .todo: "To Do"
        case .blocked: "Blocked"
        case .inProgress: "In Progress"
        case .review: "Review"
        case .done: "Done"
        case .obe: "OBE"
        case .canceled: "Canceled"
        }
    }

    var category: StatusCategory {
        switch self {
        case .todo: .toDo
        case .blocked: .inProgress
        case .inProgress: .inProgress
        case .review: .inProgress
        case .done: .done
        case .obe: .obe
        case .canceled: .closed
        }
    }

    /// Open work is To Do, Blocked, In Progress and Review. Done, OBE and Canceled are not open.
    var isOpen: Bool { category.isOpen }

    /// Done, OBE and Canceled each need a close statement that says how the ticket was closed.
    var requiresCloseStatement: Bool {
        switch self {
        case .done, .obe, .canceled: true
        case .todo, .blocked, .inProgress, .review: false
        }
    }
}

enum WorkItemPriority: String, Codable, CaseIterable, Identifiable, Sendable, CustomStringConvertible {
    case highest, high, medium, low, lowest

    var id: String { rawValue }

    /// Higher number = more urgent. Used for sorting.
    var rank: Int {
        switch self {
        case .highest: 5
        case .high: 4
        case .medium: 3
        case .low: 2
        case .lowest: 1
        }
    }

    var description: String {
        switch self {
        case .highest: "Highest"
        case .high: "High"
        case .medium: "Medium"
        case .low: "Low"
        case .lowest: "Lowest"
        }
    }
}

enum WorkItemResolution: String, Codable, CaseIterable, Identifiable, Sendable, CustomStringConvertible {
    case none, done, wontDo, duplicate, cannotReproduce

    var id: String { rawValue }

    var description: String {
        switch self {
        case .none: "None"
        case .done: "Done"
        case .wontDo: "Won't Do"
        case .duplicate: "Duplicate"
        case .cannotReproduce: "Cannot Reproduce"
        }
    }
}

/// Bug severity, color-coded in the UI: Critical red, High orange, Medium yellow, Low green.
enum BugSeverity: String, Codable, CaseIterable, Identifiable, Sendable, CustomStringConvertible {
    case critical, high, medium, low

    var id: String { rawValue }

    var description: String {
        switch self {
        case .critical: "Critical"
        case .high: "High"
        case .medium: "Medium"
        case .low: "Low"
        }
    }
}

/// Which estimate a ticket type carries (agile practice: points for Story, hours for Task and Sub-task).
enum EstimateKind: Sendable {
    case storyPoints, hours, none
}

extension WorkItemType {
    var estimateKind: EstimateKind {
        switch self {
        case .story: .storyPoints
        case .task, .subtask: .hours
        case .epic, .bug, .changeRequest, .job: .none
        }
    }
}
