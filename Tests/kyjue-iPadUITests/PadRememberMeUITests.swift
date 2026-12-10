import XCTest

/// iPad port of RememberMeUITests (Mac). Checks Remember me on the sign-in screen.
@MainActor
final class PadRememberMeUITests: XCTestCase {
    private func launch(pinRememberMe: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        var args = ["-kyjueUITestMode", "YES"]
        if pinRememberMe { args += ["-kyjue.rememberMe", "YES"] }
        app.launchArguments = args
        app.launch()
        return app
    }

    func testRememberMeFillsInTheUsernameOnTheNextLaunch() {
        let first = launch(pinRememberMe: true)
        XCTAssertTrue(PadDriver.signIn(first), "Sign-in did not complete on the first launch")
        first.terminate()

        let second = launch(pinRememberMe: true)
        let remembered = second.textFields["Username"]
        XCTAssertTrue(remembered.waitForExistence(timeout: 30), "Sign-in screen did not appear on the second launch")
        XCTAssertEqual(remembered.value as? String, PadDriver.username, "Remember me should fill in the last username")
        let secret = second.secureTextFields["Password or access token"]
        XCTAssertTrue(PadDriver.isEmpty(secret), "The password must never be remembered")
        second.terminate()
    }

    func testTurningRememberMeOffForgetsTheUsernameRightAway() {
        // Launch 1: Remember me on, sign in once so a username is saved.
        let setup = launch(pinRememberMe: false)
        XCTAssertTrue(setup.textFields["Username"].waitForExistence(timeout: 30), "Sign-in screen did not appear")
        let setupSwitch = setup.switches["Remember me"]
        XCTAssertTrue(setupSwitch.waitForExistence(timeout: 5), "Remember me switch not found")
        PadDriver.dismissKeyboard(setup)
        if !PadDriver.isOn(setupSwitch) { PadDriver.toggle(setupSwitch) }
        XCTAssertTrue(PadDriver.isOn(setupSwitch), "Remember me should be on before signing in")
        XCTAssertTrue(PadDriver.signIn(setup), "Sign-in did not complete")
        setup.terminate()

        // Launch 2: the saved username is prefilled. Turn Remember me off; the username must be cleared at once.
        let first = launch(pinRememberMe: false)
        let username = first.textFields["Username"]
        XCTAssertTrue(username.waitForExistence(timeout: 30), "Sign-in screen did not appear")
        XCTAssertEqual(username.value as? String, PadDriver.username, "Precondition: the saved username should show")
        let remember = first.switches["Remember me"]
        XCTAssertTrue(PadDriver.isOn(remember), "Precondition: Remember me should be on")
        PadDriver.dismissKeyboard(first)
        // Tap the switch's knob side; tapping its label does not always toggle it on iPad.
        PadDriver.toggle(remember)
        XCTAssertFalse(PadDriver.isOn(remember), "Tapping Remember me should turn it off")
        first.terminate()

        // Launch 3: Remember me forced on, so the prefill would run. The field must be empty.
        let second = launch(pinRememberMe: true)
        let emptyField = second.textFields["Username"]
        XCTAssertTrue(emptyField.waitForExistence(timeout: 30), "Sign-in screen did not appear on the next launch")
        XCTAssertTrue(PadDriver.isEmpty(emptyField), "Turning Remember me off should forget the username")
        second.terminate()
    }
}
