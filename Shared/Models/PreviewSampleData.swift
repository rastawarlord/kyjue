import Foundation
import SwiftData

/// Seeds one sample project with eight items on first launch (only when no projects exist).
@MainActor
enum PreviewSampleData {
    /// `name` lets each app seed its own sample project name ("Kyjue Mac", "Kyjue iPad").
    static func seedIfNeeded(in context: ModelContext, name: String = "Kyjue Mac") {
        let count = (try? context.fetchCount(FetchDescriptor<Project>())) ?? 0
        guard count == 0 else { return }

        let project = Project(
            name: name,
            key: "KJU",
            category: "Software",
            lead: "You",
            projectDescription: "Sample project for exploring Kyjue."
        )
        context.insert(project)

        func make(
            _ type: WorkItemType,
            _ summary: String,
            _ status: WorkItemStatus,
            _ priority: WorkItemPriority,
            parent: WorkItem? = nil
        ) -> WorkItem {
            let item = WorkItemService.createItem(
                in: project,
                type: type,
                summary: summary,
                priority: priority,
                parent: parent,
                context: context
            )
            if status != .todo {
                item.status = status
                if status == .done {
                    item.resolution = .done
                    item.resolutionDate = .now
                }
            }
            return item
        }

        let epic = make(.epic, "Ship Kyjue v1.0 MVP", .inProgress, .highest)
        let switcher = make(.story, "Create project switcher", .done, .high, parent: epic)
        let listStory = make(.story, "Work item list with search and filters", .inProgress, .high, parent: epic)
        _ = make(.subtask, "Wire filter pills to query", .inProgress, .low, parent: listStory)
        _ = make(.task, "Design Kanban card layout", .todo, .medium)
        _ = make(.bug, "Card title truncates on compact width", .blocked, .medium)
        _ = make(.changeRequest, "Adopt semantic system colors", .done, .low)
        _ = make(.job, "Nightly JSON backup export", .todo, .lowest)

        // Sample schedule so the timeline has bars and a dependency to show.
        let cal = Calendar.current
        func day(_ offset: Int) -> Date { cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: .now)) ?? .now }
        epic.targetStart = day(-21)
        epic.targetEnd = day(42)
        switcher.targetStart = day(-21)
        switcher.targetEnd = day(-10)
        listStory.targetStart = day(-9)
        listStory.targetEnd = day(7)
        for item in project.items where item.type == .task || item.type == .bug {
            item.targetStart = day(8)
            item.targetEnd = day(18)
        }
        let program = ProgramIncrement(name: "PI 1", startDate: day(-5))
        context.insert(program)
        program.project = project
        let sprint = Sprint(name: "Sprint 1", startDate: day(-5), lengthDays: 14)
        context.insert(sprint)
        sprint.project = project
        sprint.program = program
        listStory.sprint = sprint
        // The switcher story must finish before the list story starts.
        context.insert(WorkItemLink(type: .blocks, source: switcher, target: listStory))
    }
}
