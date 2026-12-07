import XCTest

/// Checks Remember me on the sign-in screen: after a successful sign-in, the next launch fills in the username.
@MainActor
final class RememberMeUITests: XCTestCase {
    private let testUsername = "uitest-admin"
    private let testPassword = "UITest-Pass-2026"

    private func launch(extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-kyjueUITestMode", "YES", "-kyjue.rememberMe", "YES"] + extraArguments
        app.launch()
        app.activate()
        return app
    }

    func testRememberMeFillsInTheUsernameOnTheNextLaunch() {
        // First launch: sign in with the test account.
        let first = launch(extraArguments: ["-kyjue.lastUsername", ""])
        let username = first.textFields["Username"]
        XCTAssertTrue(username.waitForExistence(timeout: 15), "Sign-in screen did not appear")
        username.click()
        first.typeKey("a", modifierFlags: .command)
        username.typeText(testUsername)
        let password = first.secureTextFields["Password or access token"]
        password.click()
        password.typeText(testPassword)
        first.buttons["Sign In"].click()
        XCTAssertTrue(username.waitForNonExistence(timeout: 15), "Sign-in did not complete")
        first.terminate()

        // Second launch: nothing is typed. The username must already be there.
        let second = launch()
        let remembered = second.textFields["Username"]
        XCTAssertTrue(remembered.waitForExistence(timeout: 15), "Sign-in screen did not appear on the second launch")
        XCTAssertEqual(remembered.value as? String, testUsername, "Remember me should fill in the last username")
        XCTAssertEqual(second.secureTextFields["Password or access token"].value as? String ?? "", "", "The password must never be remembered")
        second.terminate()
    }

    func testUncheckingRememberMeForgetsTheUsernameRightAway() {
        // Launch 1: make sure Remember me is on, then sign in once so a username is saved.
        // No -kyjue.rememberMe argument: a launch argument would pin the setting, so clicks could not change it.
        let setup = plainLaunch()
        let setupUsername = setup.textFields["Username"]
        XCTAssertTrue(setupUsername.waitForExistence(timeout: 15), "Sign-in screen did not appear")
        let setupRemember = setup.checkBoxes["Remember me"]
        XCTAssertTrue(setupRemember.waitForExistence(timeout: 5), "Remember me checkbox not found")
        if (setupRemember.value as? Int) == 0 { setupRemember.click() }
        XCTAssertEqual(setupRemember.value as? Int, 1, "Remember me should be on before signing in")
        signIn(setup, username: setupUsername)
        XCTAssertTrue(setupUsername.waitForNonExistence(timeout: 15), "Sign-in did not complete")
        setup.terminate()

        // Launch 2: the saved username is prefilled. Uncheck Remember me; the username must be cleared right away.
        let first = plainLaunch()
        let username = first.textFields["Username"]
        XCTAssertTrue(username.waitForExistence(timeout: 15), "Sign-in screen did not appear")
        XCTAssertEqual(username.value as? String, testUsername, "Precondition: Remember me should show the saved username")
        let remember = first.checkBoxes["Remember me"]
        XCTAssertEqual(remember.value as? Int, 1, "Precondition: Remember me should be checked")
        remember.click()
        XCTAssertEqual(remember.value as? Int, 0, "Clicking Remember me should uncheck it")
        first.terminate()

        // Launch 3: Remember me forced on, so prefill would run. An uncleared name would show up here.
        let second = XCUIApplication()
        second.launchArguments = ["-kyjueUITestMode", "YES", "-kyjue.rememberMe", "YES"]
        second.launch()
        second.activate()
        let emptyField = second.textFields["Username"]
        XCTAssertTrue(emptyField.waitForExistence(timeout: 15), "Sign-in screen did not appear on the next launch")
        XCTAssertEqual(emptyField.value as? String ?? "", "", "Unchecking Remember me should forget the username")
        second.terminate()
    }

    private func plainLaunch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-kyjueUITestMode", "YES"]
        app.launch()
        app.activate()
        return app
    }

    private func signIn(_ app: XCUIApplication, username: XCUIElement) {
        username.click()
        app.typeKey("a", modifierFlags: .command)
        username.typeText(testUsername)
        let password = app.secureTextFields["Password or access token"]
        password.click()
        password.typeText(testPassword)
        app.buttons["Sign In"].click()
    }
}
