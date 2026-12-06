import XCTest
@testable import Kyjue

/// Backlog-to-sprint: which item may move into the active sprint.
@MainActor
final class BacklogSprintRulesTests: XCTestCase {
    private func item(_ n: Int, in sprint: Sprint? = nil) -> WorkItem {
        let item = WorkItem(itemKey: "KJU-\(n)", numericId: n, summary: "Story \(n)", status: .todo, assignee: "")
        item.sprint = sprint
        return item
    }

    private func sprint(_ name: String) -> Sprint {
        Sprint(name: name, startDate: .now)
    }

    func testTargetSprintIsTheActiveSprintWhenTheItemIsInTheBacklog() {
        let active = sprint("Sprint 2")
        XCTAssertTrue(BacklogSprintRules.targetSprint(for: item(1), active: active) === active)
    }

    func testTargetSprintIsNilWhenTheItemIsAlreadyInTheActiveSprint() {
        let active = sprint("Sprint 2")
        XCTAssertNil(BacklogSprintRules.targetSprint(for: item(1, in: active), active: active))
    }

    func testTargetSprintIsNilWhenThereIsNoActiveSprint() {
        XCTAssertNil(BacklogSprintRules.targetSprint(for: item(1), active: nil))
    }
}
