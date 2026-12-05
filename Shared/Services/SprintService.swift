import Foundation
import SwiftData

/// Starts, completes, and tracks two-week sprints.
@MainActor
enum SprintService {
    static func activeSprint(in project: Project) -> Sprint? {
        project.sprints.first { $0.state == .active }
    }

    /// Starts a new two-week sprint today. Call only when no sprint is active.
    @discardableResult
    static func startTwoWeekSprint(in project: Project, context: ModelContext) -> Sprint {
        let number = project.sprints.count + 1
        let sprint = Sprint(name: "Sprint \(number)", startDate: Calendar.current.startOfDay(for: .now), lengthDays: 14)
        context.insert(sprint)
        sprint.project = project
        return sprint
    }

    /// Closes the sprint. Unfinished items return to the backlog so they can be planned again.
    static func complete(_ sprint: Sprint, context: ModelContext) {
        sprint.state = .closed
        for item in sprint.items.filter({ $0.status != .done }) {
            item.sprint = nil
            WorkItemService.record(field: "Sprint", from: sprint.name, to: "Backlog", on: item, context: context)
        }
    }

    /// Adds an item to a sprint (or removes it when `sprint` is nil) and records the change.
    static func assign(_ item: WorkItem, to sprint: Sprint?, context: ModelContext) {
        let old = item.sprint
        guard old?.id != sprint?.id else { return }
        item.sprint = sprint
        item.updatedAt = .now
        WorkItemService.record(field: "Sprint", from: old?.name ?? "Backlog", to: sprint?.name ?? "Backlog", on: item, context: context)
    }

    static func progress(of sprint: Sprint) -> (done: Int, total: Int) {
        (sprint.items.filter { $0.status == .done }.count, sprint.items.count)
    }
}
