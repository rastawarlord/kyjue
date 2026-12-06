import XCTest
import SwiftData
@testable import Kyjue

@MainActor
final class SprintProgressRuleTests: XCTestCase {

    /// A sprint in a fresh project, with one item per status given. Each item is assigned to the sprint.
    private func makeSprint(itemStatuses: [WorkItemStatus], archivedIndexes: Set<Int> = []) throws -> Sprint {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context)
        let sprint = Sprint(name: "Sprint 1", startDate: TestSupport.referenceDay)
        sprint.project = project
        context.insert(sprint)
        for (index, status) in itemStatuses.enumerated() {
            let item = WorkItemService.createItem(in: project, type: .task, summary: "Progress item \(index)", context: context)
            item.status = status
            item.archived = archivedIndexes.contains(index)
            item.sprint = sprint
        }
        return sprint
    }

    func testSprintProgressLeavesOutOBEAndCanceledItemsFromBothDoneAndTotal() throws {
        // Done, To Do, OBE, Canceled: two items count, one of them Done.
        let sprint = try makeSprint(itemStatuses: [.done, .todo, .obe, .canceled])
        let progress = SprintService.progress(of: sprint)
        XCTAssertEqual(progress.done, 1)
        XCTAssertEqual(progress.total, 2)
    }

    func testSprintProgressStillCountsArchivedDoneItems() throws {
        // Done, archived Done, To Do: all three count, two of them Done.
        let sprint = try makeSprint(itemStatuses: [.done, .done, .todo], archivedIndexes: [1])
        let progress = SprintService.progress(of: sprint)
        XCTAssertEqual(progress.done, 2)
        XCTAssertEqual(progress.total, 3)
    }

    func testSprintProgressIsZeroOutOfZeroWhenTheSprintHoldsOnlyOBEAndCanceledItems() throws {
        let sprint = try makeSprint(itemStatuses: [.obe, .canceled])
        let progress = SprintService.progress(of: sprint)
        XCTAssertEqual(progress.done, 0)
        XCTAssertEqual(progress.total, 0)
    }
}
