import XCTest
@testable import Kyjue

/// Backlog due-window rule: Done items never count as overdue.
@MainActor
final class BacklogSeverityAndDueTests: XCTestCase {
    func testDoneItemWithPastDueDateIsExcludedFromTheOverdueWindow() {
        let now = TestSupport.referenceDay
        let doneItem = WorkItem(itemKey: "KJU-1", numericId: 1, summary: "Finished work",
                                status: .done, dueDate: TestSupport.day(-3, from: now))
        let filter = BacklogFilter(due: .overdue)
        XCTAssertFalse(filter.matches(doneItem, now: now),
                       "A Done item with a due date in the past must not appear under Overdue.")
    }
}
