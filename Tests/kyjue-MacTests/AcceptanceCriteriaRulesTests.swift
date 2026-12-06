import XCTest
@testable import Kyjue

/// Acceptance criteria rules: which items are missing criteria, and how many.
final class AcceptanceCriteriaRulesTests: XCTestCase {
    private func item(_ n: Int, criteria: String) -> WorkItem {
        let item = WorkItem(itemKey: "KJU-\(n)", numericId: n, summary: "Item \(n)", status: .todo, assignee: "")
        item.acceptanceCriteria = criteria
        return item
    }

    func testIsMissingReturnsTrueWhenCriteriaIsEmptyText() {
        XCTAssertTrue(AcceptanceCriteriaRules.isMissing(""))
    }

    func testIsMissingReturnsTrueWhenCriteriaContainsOnlySpacesAndLineBreaks() {
        XCTAssertTrue(AcceptanceCriteriaRules.isMissing("   \n\t  "))
    }

    func testIsMissingReturnsFalseWhenCriteriaHasAnyVisibleText() {
        XCTAssertFalse(AcceptanceCriteriaRules.isMissing("User can sign in with a valid password."))
    }

    func testMissingCountCountsOnlyItemsWithBlankCriteria() {
        let items = [item(1, criteria: ""), item(2, criteria: "Given a cart, when checkout, then an order exists."), item(3, criteria: " \n ")]
        XCTAssertEqual(AcceptanceCriteriaRules.missingCount(in: items), 2)
    }

    func testMissingCountIsZeroWhenEveryItemHasCriteria() {
        let items = [item(1, criteria: "Works."), item(2, criteria: "Also works.")]
        XCTAssertEqual(AcceptanceCriteriaRules.missingCount(in: items), 0)
    }

    func testMissingCountIsZeroWhenThereAreNoItems() {
        XCTAssertEqual(AcceptanceCriteriaRules.missingCount(in: []), 0)
    }
}
