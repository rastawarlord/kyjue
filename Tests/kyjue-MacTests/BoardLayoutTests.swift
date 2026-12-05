import XCTest
@testable import Kyjue

final class BoardLayoutTests: XCTestCase {
    func testColumnsShareWidthAfterTitleColumn() {
        // 1520 = 220 title + 5 columns of 260, so the board exactly fills the width.
        XCTAssertEqual(BoardLayout.columnWidth(available: 1520, columnCount: 5), 260)
        XCTAssertEqual(BoardLayout.columnWidth(available: 1820, columnCount: 5), 320)
    }

    func testColumnsNeverNarrowerThanMinimum() {
        XCTAssertEqual(BoardLayout.columnWidth(available: 600, columnCount: 5), BoardLayout.minColumnWidth)
        XCTAssertEqual(BoardLayout.columnWidth(available: 0, columnCount: 5), BoardLayout.minColumnWidth)
    }

    func testColumnWidthGrowsWhenWindowGrows() {
        let narrow = BoardLayout.columnWidth(available: 1600, columnCount: 5)
        let wide = BoardLayout.columnWidth(available: 2000, columnCount: 5)
        XCTAssertGreaterThan(wide, narrow)
    }

    func testGridWidthMatchesAvailableWhenNotClamped() {
        let available: CGFloat = 1700
        let width = BoardLayout.columnWidth(available: available, columnCount: 5)
        XCTAssertEqual(BoardLayout.gridWidth(columnWidth: width, columnCount: 5), available, accuracy: 0.5)
    }

    func testZeroColumnsDoesNotCrash() {
        XCTAssertEqual(BoardLayout.columnWidth(available: 1000, columnCount: 0), 780)
    }
}
