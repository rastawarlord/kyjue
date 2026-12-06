import XCTest
@testable import Kyjue

/// Drop rules for the Kanban board: where a card lands and how it sorts between its neighbours.
final class KanbanDropRulesTests: XCTestCase {
    func testPointerAboveEveryCardGivesSlotZeroForEmptyLaneTop() {
        XCTAssertEqual(KanbanDropRules.slotIndex(cardMidYs: [], pointY: 10), 0)
    }

    func testPointerAboveFirstCardGivesSlotZeroSoCardGoesToTop() {
        XCTAssertEqual(KanbanDropRules.slotIndex(cardMidYs: [50, 120, 190], pointY: 20), 0)
    }

    func testPointerBetweenSecondAndThirdCardGivesSlotTwo() {
        XCTAssertEqual(KanbanDropRules.slotIndex(cardMidYs: [50, 120, 190], pointY: 150), 2)
    }

    func testPointerBelowLastCardGivesSlotAfterLastCard() {
        XCTAssertEqual(KanbanDropRules.slotIndex(cardMidYs: [50, 120, 190], pointY: 400), 3)
    }

    func testSortOrderForEmptyColumnUsesFallbackNumericId() {
        XCTAssertEqual(KanbanDropRules.sortOrder(above: nil, below: nil, fallback: 7), 7)
    }

    func testSortOrderAboveFirstCardGoesBeforeIt() {
        XCTAssertEqual(KanbanDropRules.sortOrder(above: nil, below: 5, fallback: 99), 4)
    }

    func testSortOrderBelowLastCardGoesAfterIt() {
        XCTAssertEqual(KanbanDropRules.sortOrder(above: 5, below: nil, fallback: 99), 6)
    }

    func testSortOrderBetweenTwoCardsIsTheMidpoint() {
        XCTAssertEqual(KanbanDropRules.sortOrder(above: 2, below: 4, fallback: 99), 3)
    }
}
