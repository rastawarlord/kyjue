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

    var description: String {
        switch self {
        case .toDo: "To Do"
        case .inProgress: "In Progress"
        case .done: "Done"
        }
    }
}

enum WorkItemStatus: String, Codable, CaseIterable, Identifiable, Sendable, CustomStringConvertible {
    case todo, blocked, inProgress, review, done

    var id: String { rawValue }

    var description: String {
        switch self {
        case .todo: "To Do"
        case .blocked: "Blocked"
        case .inProgress: "In Progress"
        case .review: "Review"
        case .done: "Done"
        }
    }

    var category: StatusCategory {
        switch self {
        case .todo: .toDo
        case .blocked: .inProgress
        case .inProgress: .inProgress
        case .review: .inProgress
        case .done: .done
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
