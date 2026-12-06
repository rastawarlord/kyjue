import Foundation

/// One filter setting: anything, nothing (empty), or one specific value.
enum BacklogChoice<Value: Hashable>: Hashable {
    case any
    case none
    case value(Value)
}

/// Due-date windows for the Backlog due filter.
enum BacklogDueWindow: String, CaseIterable, Identifiable {
    case overdue, nextTwoWeeks, noDueDate

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overdue: "Overdue"
        case .nextTwoWeeks: "Due in the next 14 days"
        case .noDueDate: "No due date"
        }
    }
}

/// Every Backlog filter in one value. Defaults mean "show everything".
struct BacklogFilter: Equatable {
    var type: WorkItemType?
    var priority: WorkItemPriority?
    var severity: BugSeverity?
    var status: WorkItemStatus?
    var assignee: BacklogChoice<String> = .any
    var sprint: BacklogChoice<UUID> = .any
    var epic: BacklogChoice<UUID> = .any
    var label: BacklogChoice<String> = .any
    var due: BacklogDueWindow?

    var isActive: Bool { self != BacklogFilter() }

    /// Whether the item passes every active filter. `now` is injected so the due windows are testable.
    func matches(_ item: WorkItem, now: Date = .now) -> Bool {
        // Archived items are hidden from the default lists (owner decision, 2026-12-06).
        if !WorkItem.isVisible(item) { return false }
        if let type, item.type != type { return false }
        if let priority, item.priority != priority { return false }
        if let severity, item.severity != severity { return false }
        if let status, item.status != status { return false }
        switch assignee {
        case .any: break
        case .none: if !item.assignee.trimmingCharacters(in: .whitespaces).isEmpty { return false }
        case .value(let name): if item.assignee != name { return false }
        }
        switch sprint {
        case .any: break
        case .none: if item.sprint != nil { return false }
        case .value(let id): if item.sprint?.id != id { return false }
        }
        switch epic {
        case .any: break
        case .none: if item.parent != nil { return false }
        case .value(let id): if item.parent?.id != id { return false }
        }
        switch label {
        case .any: break
        case .none: if !item.labels.isEmpty { return false }
        case .value(let name): if !item.labels.contains(name) { return false }
        }
        if let due {
            switch due {
            case .noDueDate:
                if item.dueDate != nil { return false }
            // Done items never count in either window (owner decision, 2026-12-06).
            case .overdue:
                guard let date = item.dueDate, date < now, item.status.isOpen else { return false }
            case .nextTwoWeeks:
                guard let date = item.dueDate, date >= now, item.status.isOpen,
                      date <= now.addingTimeInterval(14 * 24 * 60 * 60) else { return false }
            }
        }
        return true
    }
}
