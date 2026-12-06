import XCTest
@testable import Kyjue

/// The approval queue: which Change Requests wait for a decision.
@MainActor
final class ApprovalQueueRulesTests: XCTestCase {
    private func change(_ n: Int, approver: String, approved: Bool = false, status: WorkItemStatus = .review,
                        type: WorkItemType = .changeRequest) -> WorkItem {
        let item = WorkItem(itemKey: "KJU-\(n)", numericId: n, summary: "Change \(n)", status: status, assignee: "")
        item.type = type
        item.approver = approver
        if approved { item.approvedAt = Date(timeIntervalSince1970: 1_800_000_000); item.approvedBy = approver }
        return item
    }

    func testPendingListsChangeRequestsThatNameAnApproverAndAreNotYetApproved() {
        let items = [change(1, approver: "Priya"), change(2, approver: "")]
        XCTAssertEqual(ApprovalQueueRules.pending(in: items).map(\.itemKey), ["KJU-1"])
    }

    func testPendingLeavesOutAlreadyApprovedItems() {
        let items = [change(1, approver: "Priya", approved: true)]
        XCTAssertTrue(ApprovalQueueRules.pending(in: items).isEmpty)
    }

    func testPendingLeavesOutItemsThatAreDone() {
        let items = [change(1, approver: "Priya", status: .done)]
        XCTAssertTrue(ApprovalQueueRules.pending(in: items).isEmpty)
    }

    func testPendingLeavesOutItemsThatAreNotChangeRequests() {
        let items = [change(1, approver: "Priya", type: .story)]
        XCTAssertTrue(ApprovalQueueRules.pending(in: items).isEmpty)
    }
}
