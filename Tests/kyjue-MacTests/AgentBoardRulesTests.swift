import XCTest
@testable import Kyjue

/// Rules behind the iPhone Needs You and Agents screens, and the blocked alert sent to the Watch.
final class AgentBoardRulesTests: XCTestCase {
    private func item(_ n: Int, status: WorkItemStatus = .todo, assignee: String = "") -> WorkItem {
        WorkItem(itemKey: "KJU-\(n)", numericId: n, summary: "Item \(n)", status: status, assignee: assignee)
    }

    func testNeedsYouListsBlockedAndReviewItemsAndLeavesOutTodoAndDone() {
        let items = [item(1, status: .todo), item(2, status: .blocked), item(3, status: .review), item(4, status: .done)]
        XCTAssertEqual(AgentBoardRules.needsYou(items).map(\.numericId), [2, 3])
    }

    func testOpenByAssigneeSortsBlockedFirstAndPutsUnassignedLast() {
        let items = [
            item(1, assignee: ""),
            item(2, status: .inProgress, assignee: "review-agent"),
            item(3, status: .blocked, assignee: "review-agent"),
            item(4, status: .done, assignee: "review-agent")
        ]
        let groups = AgentBoardRules.openByAssignee(items)
        XCTAssertEqual(groups.map(\.name), ["review-agent", ""])
        XCTAssertEqual(groups[0].items.map(\.numericId), [3, 2], "the blocked item comes first and done work is left out")
    }

    func testNewlyBlockedReturnsOnlyItemsMissingFromThePreviousSnapshot() {
        let a = BlockedItemSnapshot(id: "a", key: "KJU-1", summary: "One")
        let b = BlockedItemSnapshot(id: "b", key: "KJU-2", summary: "Two")
        XCTAssertEqual(BlockedSnapshotCoding.newlyBlocked(previous: [a], current: [a, b]), [b])
    }

    func testBlockedSnapshotSurvivesTheWatchEncodingRoundTrip() {
        let items = [BlockedItemSnapshot(id: "x", key: "KJU-9", summary: "Waiting on API key")]
        let data = BlockedSnapshotCoding.encode(items)
        XCTAssertEqual(BlockedSnapshotCoding.decode(data), items)
        XCTAssertEqual(BlockedSnapshotCoding.decode(nil), [])
    }
}
