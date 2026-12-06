import Foundation
import SwiftData

/// Sprint and PI rules.
/// - A sprint is 2 weeks. Closing it makes that day backlog grooming, and the next sprint starts the day after.
/// - Unfinished work rolls into the next sprint, at the top of its list.
/// - If the PI has no room for another sprint, unfinished work goes to the Backlog for PI planning.
/// - Days left over at the end of a PI stay empty for PI planning.
@MainActor
enum SprintService {
    static func activeSprint(in project: Project) -> Sprint? {
        project.sprints.first { $0.state == .active }
    }

    /// The PI that contains `now`, or the most recent one.
    static func currentProgram(in project: Project, now: Date = .now) -> ProgramIncrement? {
        project.programIncrements.first { $0.startDate <= now && now < $0.endDate }
            ?? project.programIncrements.max { $0.startDate < $1.startDate }
    }

    static func sprintEnd(from start: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: SprintCadence.sprintLengthDays, to: start) ?? start
    }

    /// Starts a sprint today in the current PI. If that PI has no room, starts a new PI where it ends.
    @discardableResult
    static func startTwoWeekSprint(in project: Project, context: ModelContext, now: Date = .now) -> Sprint {
        let today = Calendar.current.startOfDay(for: now)
        let (program, start) = program(fitting: today, in: project, context: context)
        let sprint = Sprint(name: nextSprintName(in: project), startDate: start, lengthDays: SprintCadence.sprintLengthDays)
        context.insert(sprint)
        sprint.project = project
        sprint.program = program
        return sprint
    }

    /// Closes a sprint and rolls its unfinished work forward. The next sprint starts tomorrow,
    /// so today is grooming. Without room in the PI, the work goes to the Backlog.
    static func complete(_ sprint: Sprint, context: ModelContext, now: Date = .now) {
        guard sprint.state == .active else { return }
        sprint.state = .closed
        sprint.closedAt = now

        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        var next: Sprint?
        if let project = sprint.project, let program = sprint.program, sprintEnd(from: tomorrow) <= program.endDate {
            let created = Sprint(name: nextSprintName(in: project), startDate: tomorrow, lengthDays: SprintCadence.sprintLengthDays)
            created.state = .future
            context.insert(created)
            created.project = project
            created.program = program
            next = created
        }

        // Closed-category items (Done, OBE, Canceled) are archived with the sprint and never roll over.
        for item in sprint.items where !item.status.isOpen {
            item.archived = true
        }
        let unfinished = sprint.items
            .filter { $0.status.isOpen }
            .sorted { $0.sortOrder < $1.sortOrder }
        // Put rolled-over work at the top of the list, in its original order.
        let base = (sprint.project?.items.map(\.sortOrder).min() ?? 0) - Double(unfinished.count)
        for (index, item) in unfinished.enumerated() {
            assign(item, to: next, context: context)
            item.sortOrder = base + Double(index)
        }
    }

    /// Closes any active sprint whose end date has passed, which rolls its work forward.
    /// Then starts any future sprint whose start date has arrived and that has no active sprint beside it.
    static func advance(_ project: Project, context: ModelContext, now: Date = .now) {
        var closed = 0
        while let overdue = project.sprints.first(where: { $0.state == .active && $0.endDate <= now }), closed < 200 {
            complete(overdue, context: context, now: now)
            closed += 1
        }
        guard activeSprint(in: project) == nil else { return }
        if let due = project.sprints
            .filter({ $0.state == .future && $0.startDate <= now })
            .min(by: { $0.startDate < $1.startDate }) {
            due.state = .active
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

    /// The one sprint counting rule, used by progress and burndown. Every item counts except OBE and Canceled.
    /// Archived items still count, so a closed sprint keeps its final numbers.
    static func countedItems(in items: [WorkItem]) -> [WorkItem] {
        items.filter { $0.status != .obe && $0.status != .canceled }
    }

    /// Done counts as complete. The total is the counted items (see `countedItems(in:)`).
    static func progress(of sprint: Sprint) -> (done: Int, total: Int) {
        let counted = countedItems(in: sprint.items)
        return (counted.filter { $0.status == .done }.count, counted.count)
    }

    // MARK: - Private

    private static func nextSprintName(in project: Project) -> String {
        "Sprint \(project.sprints.count + 1)"
    }

    /// A PI with room for a sprint at `start`. Creates the next PI when the current one is full.
    private static func program(fitting start: Date, in project: Project, context: ModelContext) -> (ProgramIncrement, Date) {
        let covering = project.programIncrements.first { $0.startDate <= start && start < $0.endDate }
        if let covering, sprintEnd(from: start) <= covering.endDate {
            return (covering, start)
        }
        let newStart = covering?.endDate ?? start
        let program = ProgramIncrement(name: "PI \(project.programIncrements.count + 1)", startDate: newStart)
        context.insert(program)
        program.project = project
        return (program, newStart)
    }
}
