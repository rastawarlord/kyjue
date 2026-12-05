import Foundation
import SwiftData

/// Seeds one sample project with eight items on first launch (only when no projects exist).
@MainActor
enum PreviewSampleData {
    static func seedIfNeeded(in context: ModelContext) {
        let count = (try? context.fetchCount(FetchDescriptor<Project>())) ?? 0
        guard count == 0 else { return }

        let project = Project(
            name: "Kyjue iOS",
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
        _ = make(.story, "Create project switcher", .done, .high, parent: epic)
        let listStory = make(.story, "Work item list with search and filters", .inProgress, .high, parent: epic)
        _ = make(.subtask, "Wire filter pills to query", .inProgress, .low, parent: listStory)
        _ = make(.task, "Design Kanban card layout", .todo, .medium)
        _ = make(.bug, "Card title truncates on compact width", .todo, .medium)
        _ = make(.changeRequest, "Adopt semantic system colors", .done, .low)
        _ = make(.job, "Nightly JSON backup export", .todo, .lowest)
    }
}
