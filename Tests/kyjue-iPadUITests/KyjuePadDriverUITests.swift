import XCTest

/// Debug driver for the iPad app. Signs in as the test administrator, then records a screenshot.
/// The app only has this test account in debug builds launched with `-kyjueUITestMode YES`.
final class KyjuePadDriverUITests: XCTestCase {
    private func clearAndType(_ field: XCUIElement, _ text: String) {
        field.tap()
        if let current = field.value as? String, !current.isEmpty, current != field.placeholderValue {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        field.typeText(text)
    }

    func testSignInAsUITestAdministratorAndRecordScreen() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-kyjueUITestMode", "YES"]
        app.launch()

        let username = app.textFields["Username"]
        XCTAssertTrue(username.waitForExistence(timeout: 30), "Sign-in screen did not appear")
        clearAndType(username, "uitest-admin")

        let secret = app.secureTextFields["Password or access token"]
        XCTAssertTrue(secret.waitForExistence(timeout: 5))
        secret.tap()
        secret.typeText("UITest-Pass-2026")

        app.buttons["Sign In"].tap()
        sleep(3)

        // Dismiss the on-screen keyboard if one is still showing.
        if app.keyboards.firstMatch.exists {
            let keys = app.keyboards.buttons
            for label in ["Return", "Done", "return", "Hide keyboard"] where keys[label].exists {
                keys[label].tap()
                break
            }
            sleep(1)
        }

        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "after-sign-in"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
