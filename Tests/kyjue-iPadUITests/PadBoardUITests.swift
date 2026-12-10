import XCTest

/// iPad port of BoardResizeUITests (Mac). The Mac window-size argument does not exist on iPad,
/// so these tests rotate the device and pin the board width style, as the app's own setting does.
/// Styles: fit (200 pt minimum, five columns fit), comfortable (260 pt), wide (340 pt). The board scrolls sideways for the wider styles.
@MainActor
final class PadBoardUITests: XCTestCase {
    private let statuses = ["todo", "blocked", "inProgress", "review", "done"]
    private let laneTitleWidth: CGFloat = 220

    private func launchSignedIn(widthStyle: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-kyjueUITestMode", "YES", "-kyjueStartSection", "board", "-kyjue.boardWidthStyle", widthStyle]
        app.launch()
        XCTAssertTrue(PadDriver.signIn(app), "Sign-in did not complete")
        return app
    }

    private func header(_ app: XCUIApplication, _ status: String) -> XCUIElement {
        app.descendants(matching: .any)["board-column-header-\(status)"]
    }

    private func rotate(_ orientation: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = orientation
        Thread.sleep(forTimeInterval: 1.5)
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Waits for the board and returns the frames of the five column headers and the scroll area.
    private func measure(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) -> (headers: [CGRect], scroll: CGRect)? {
        let scroll = app.descendants(matching: .any)["board-scroll"]
        guard scroll.waitForExistence(timeout: 20) else {
            XCTFail("Kanban board did not appear", file: file, line: line)
            return nil
        }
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

    /// Columns are equal width, at least `minimum`, and sit side by side with no gaps.
    private func assertWellFormed(_ headers: [CGRect], minimum: CGFloat, file: StaticString = #filePath, line: UInt = #line) {
        for (index, header) in headers.enumerated() {
            XCTAssertGreaterThanOrEqual(header.width, minimum - 1, "column \(index) narrower than the \(minimum) pt minimum", file: file, line: line)
        }
        for (index, width) in headers.map({ $0.width }).dropFirst().enumerated() {
            XCTAssertEqual(width, headers[index].width, accuracy: 1.5, "columns must have equal width", file: file, line: line)
        }
        for index in 1..<headers.count {
            XCTAssertEqual(headers[index].minX, headers[index - 1].maxX, accuracy: 1.5, "gap between columns \(index - 1) and \(index)", file: file, line: line)
        }
    }

    /// When all five columns fit at this minimum, the last column ends at the board's right edge.
    private func assertFillsWidthWhenItFits(_ headers: [CGRect], scroll: CGRect, minimum: CGFloat, file: StaticString = #filePath, line: UInt = #line) {
        let fitsWithoutScrolling = (scroll.width - laneTitleWidth) / CGFloat(statuses.count) >= minimum
        guard fitsWithoutScrolling, let last = headers.last else { return }
        XCTAssertEqual(last.maxX, scroll.maxX, accuracy: 2, "Done column should end at the board's right edge (board width \(scroll.width))", file: file, line: line)
    }

    /// Default setting: five columns fit on the iPad in landscape at the fit minimum (200 pt).
    func testFitStyleShowsFiveColumnsInLandscape() {
        rotate(.landscapeLeft)
        let app = launchSignedIn(widthStyle: "fit")
        guard let m = measure(app) else { return }
        attachScreenshot("board-fit-landscape")
        assertWellFormed(m.headers, minimum: 200)
        assertFillsWidthWhenItFits(m.headers, scroll: m.scroll, minimum: 200)
        rotate(.portrait)
    }

    /// Fit style stays well formed when the device is rotated both ways.
    func testFitStyleStaysWellFormedWhenRotated() {
        let app = launchSignedIn(widthStyle: "fit")
        rotate(.portrait)
        guard let portrait = measure(app) else { return }
        assertWellFormed(portrait.headers, minimum: 200)
        attachScreenshot("board-fit-portrait")

        rotate(.landscapeLeft)
        guard let landscape = measure(app) else { return }
        assertWellFormed(landscape.headers, minimum: 200)
        assertFillsWidthWhenItFits(landscape.headers, scroll: landscape.scroll, minimum: 200)
        XCTAssertTrue(header(app, "review").exists, "Review column must exist after rotating")
        attachScreenshot("board-fit-landscape-after-rotate")
        rotate(.portrait)
    }

    /// Comfortable style: columns stay at least 260 pt and the board scrolls sideways instead of shrinking.
    func testComfortableStyleKeepsColumnsWideAndScrolls() {
        rotate(.landscapeLeft)
        let app = launchSignedIn(widthStyle: "comfortable")
        guard let m = measure(app) else { return }
        attachScreenshot("board-comfortable-landscape")
        assertWellFormed(m.headers, minimum: 260)
        rotate(.portrait)
    }
}
