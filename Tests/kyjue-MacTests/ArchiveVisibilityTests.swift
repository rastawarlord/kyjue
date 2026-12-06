import XCTest
import SwiftData
@testable import Kyjue

@MainActor
final class ArchiveVisibilityTests: XCTestCase {

    /// A project with one item that is already set up by the caller.
    private func makeItem(status: WorkItemStatus, archived: Bool = false, sprintState: SprintState? = nil) throws -> WorkItem {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context)
        let item = WorkItemService.createItem(in: project, type: .task, summary: "Visibility check", context: context)
        item.status = status
        item.archived = archived
        if let sprintState {
            let sprint = Sprint(name: "Sprint 1", startDate: TestSupport.referenceDay)
            sprint.state = sprintState
            sprint.project = project
            context.insert(sprint)
            item.sprint = sprint
        }
        return item
    }

    func testArchivedItemIsHiddenFromTheVisibleListEvenWhenShowingOBEAndCanceledIsTurnedOn() throws {
        let item = try makeItem(status: .todo, archived: true)
        XCTAssertTrue(WorkItem.visible([item], showingOBEAndCanceled: true).isEmpty)
    }

    func testOBEItemIsHiddenWhenShowingOBEAndCanceledIsTurnedOffEvenInAnActiveSprint() throws {
        let item = try makeItem(status: .obe, sprintState: .active)
        XCTAssertTrue(WorkItem.visible([item], showingOBEAndCanceled: false).isEmpty)
    }

    func testOBEItemIsShownOnlyWhenShowingOBEAndCanceledIsOnAndItsSprintIsActive() throws {
        let item = try makeItem(status: .obe, sprintState: .active)
        XCTAssertEqual(WorkItem.visible([item], showingOBEAndCanceled: true).count, 1)
    }

    func testOBEItemWithNoSprintStaysHiddenWhenShowingOBEAndCanceledIsTurnedOn() throws {
        let item = try makeItem(status: .obe)
        XCTAssertTrue(WorkItem.visible([item], showingOBEAndCanceled: true).isEmpty)
    }

    func testCanceledItemInClosedSprintStaysHiddenWhenShowingOBEAndCanceledIsTurnedOn() throws {
        let item = try makeItem(status: .canceled, sprintState: .closed)
        XCTAssertTrue(WorkItem.visible([item], showingOBEAndCanceled: true).isEmpty)
    }
}
