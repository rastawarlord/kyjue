import XCTest

/// Launches the app at several window sizes and measures the Kanban board on screen.
/// Catches columns that do not follow the window width.
@MainActor
final class BoardResizeUITests: XCTestCase {
    private let statuses = ["todo", "blocked", "inProgress", "review", "done"]
    private let laneTitleWidth: CGFloat = 220
    /// Minimum for the "Fit more columns" width setting, which the tests pin with a launch argument.
    private let minColumnWidth: CGFloat = 200

    /// Test-only account from the app's debug-only UI test mode (UITestMode.swift in the app).
    private let testUsername = "uitest-admin"
    private let testPassword = "UITest-Pass-2026"

    private func launchBoard(width: Int, height: Int) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-kyjueUITestMode", "YES", "-kyjueStartSection", "board", "-kyjueWindowSize", "\(width)x\(height)", "-kyjue.boardWidthStyle", "fit"]
        app.launch()
        app.activate()
        _ = app.windows.firstMatch.waitForExistence(timeout: 15)
        signIn(app)
        return app
    }

    /// Signs in through the real login screen with the test account.
    private func signIn(_ app: XCUIApplication) {
        let username = app.textFields["Username"]
        guard username.waitForExistence(timeout: 15) else { return }
        // Remember me may have filled the field already, so replace whatever is there.
        username.click()
        app.typeKey("a", modifierFlags: .command)
        username.typeText(testUsername)
        let password = app.secureTextFields["Password or access token"]
        password.click()
        password.typeText(testPassword)
        app.buttons["Sign In"].click()
    }

    private func header(_ app: XCUIApplication, _ status: String) -> XCUIElement {
        app.descendants(matching: .any)["board-column-header-\(status)"]
    }

    /// Waits for the board, then returns the frames of the five column headers and the scroll area.
    private func measure(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) -> (headers: [CGRect], scroll: CGRect)? {
        let scroll = app.descendants(matching: .any)["board-scroll"]
        guard scroll.waitForExistence(timeout: 15) else {
            let attachment = XCTAttachment(string: app.debugDescription)
            attachment.lifetime = .keepAlways
            add(attachment)
            XCTFail("Kanban board did not appear", file: file, line: line)
            return nil
        }
        // Let the first layout pass settle; onGeometryChange runs after the first render.
        Thread.sleep(forTimeInterval: 1.0)
        var frames: [CGRect] = []
        for status in statuses {
            let element = header(app, status)
            guard element.waitForExistence(timeout: 5) else {
                XCTFail("Missing column header \(status)", file: file, line: line)
                return nil
            }
            frames.append(element.frame)
        }
        return (frames, scroll.frame)
    }

    /// Columns are equal width, at least the minimum, and sit side by side with no gaps.
    private func assertWellFormed(_ headers: [CGRect], file: StaticString = #filePath, line: UInt = #line) {
        let widths = headers.map { $0.width }
        for (index, width) in widths.enumerated() {
            XCTAssertGreaterThanOrEqual(width, minColumnWidth - 1, "column \(index) narrower than minimum", file: file, line: line)
        }
        for (index, width) in widths.dropFirst().enumerated() {
            XCTAssertEqual(width, widths[index], accuracy: 1.5, "columns must have equal width", file: file, line: line)
        }
        for index in 1..<headers.count {
            XCTAssertEqual(headers[index].minX, headers[index - 1].maxX, accuracy: 1.5, "gap between columns \(index - 1) and \(index)", file: file, line: line)
        }
    }

    /// When the window is wide enough, the last column ends at the right edge of the board, not beyond it.
    private func assertFillsWidth(_ headers: [CGRect], scroll: CGRect, file: StaticString = #filePath, line: UInt = #line) {
        let available = scroll.width
        let fitsWithoutScrolling = (available - laneTitleWidth) / CGFloat(statuses.count) >= minColumnWidth
        guard fitsWithoutScrolling, let last = headers.last else { return }
        XCTAssertEqual(last.maxX, scroll.maxX, accuracy: 2, "Done column should end at the board's right edge (board width \(available))", file: file, line: line)
    }

    func testBoardFillsWideWindow() {
        let app = launchBoard(width: 1700, height: 860)
        guard let m = measure(app) else { return }
        assertWellFormed(m.headers)
        assertFillsWidth(m.headers, scroll: m.scroll)
    }

    func testBoardScalesWhenWindowShrinks() {
        let app = launchBoard(width: 1500, height: 860)
        guard let wide = measure(app) else { return }
        app.terminate()

        let narrowApp = launchBoard(width: 1100, height: 860)
        guard let narrow = measure(narrowApp) else { return }
        assertWellFormed(narrow.headers)
        assertFillsWidth(narrow.headers, scroll: narrow.scroll)
        XCTAssertLessThan(narrow.headers[0].width, wide.headers[0].width, "columns should shrink when the window shrinks")
    }

    func testBoardScalesWhenWindowGrows() {
        let app = launchBoard(width: 1100, height: 860)
        guard let narrow = measure(app) else { return }
        app.terminate()

        let wideApp = launchBoard(width: 1800, height: 860)
        guard let wide = measure(wideApp) else { return }
        assertWellFormed(wide.headers)
        assertFillsWidth(wide.headers, scroll: wide.scroll)
        XCTAssertGreaterThan(wide.headers[0].width, narrow.headers[0].width, "columns should grow when the window grows")
    }

    func testAllFiveColumnsAreVisibleInAMediumWindow() {
        let app = launchBoard(width: 1400, height: 860)
        guard let m = measure(app) else { return }
        assertWellFormed(m.headers)
        assertFillsWidth(m.headers, scroll: m.scroll)
        XCTAssertTrue(header(app, "review").exists, "Review column must exist")
    }
}
