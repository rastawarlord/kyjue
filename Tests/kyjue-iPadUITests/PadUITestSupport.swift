import XCTest

/// Shared helpers for driving the iPad app in UI tests (debug test mode only).
enum PadDriver {
    static let username = "uitest-admin"
    static let password = "UITest-Pass-2026"

    /// Replaces whatever is in a text field with `text`.
    static func clearAndType(_ field: XCUIElement, _ text: String) {
        field.tap()
        if let current = field.value as? String, !current.isEmpty, current != field.placeholderValue {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        field.typeText(text)
    }

    /// Dismisses the on-screen keyboard if one is showing. Logs the keyboard's button labels
    /// so a missed label shows up in the test report.
    @MainActor
    static func dismissKeyboard(_ app: XCUIApplication) {
        guard app.keyboards.firstMatch.exists else { return }
        let labels = app.keyboards.buttons.allElementsBoundByIndex.map { $0.label }
        XCTContext.runActivity(named: "Keyboard buttons: \(labels)") { _ in }
        let preferred = ["go", "Go", "return", "Return", "Done", "Dismiss keyboard", "Hide keyboard"]
        if let label = preferred.first(where: { app.keyboards.buttons[$0].exists }) {
            app.keyboards.buttons[label].tap()
        } else if let other = labels.first(where: { $0.lowercased().contains("keyboard") }) {
            app.keyboards.buttons[other].tap()
        }
        _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 3)
    }

    /// True when a secure or text field holds no typed text. XCUITest reports the placeholder as the value.
    static func isEmpty(_ field: XCUIElement) -> Bool {
        let value = field.value as? String ?? ""
        return value.isEmpty || value == field.placeholderValue
    }

    /// Signs in with the test administrator. Returns false if the sign-in screen never appears.
    @MainActor
    static func signIn(_ app: XCUIApplication, timeout: TimeInterval = 30) -> Bool {
        let field = app.textFields["Username"]
        guard field.waitForExistence(timeout: timeout) else { return false }
        clearAndType(field, username)
        let secret = app.secureTextFields["Password or access token"]
        guard secret.waitForExistence(timeout: 5) else { return false }
        secret.tap()
        secret.typeText(password)
        // The keyboard's "go" key submits the form, the same as Sign In. Use it so the keyboard closes.
        if app.keyboards.buttons["go"].exists {
            app.keyboards.buttons["go"].tap()
        } else {
            app.buttons["Sign In"].tap()
        }
        return field.waitForNonExistence(timeout: timeout)
    }

    /// Flips a switch by tapping its knob side. Tapping the label centre does not toggle it on iPad.
    static func toggle(_ element: XCUIElement) {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        Thread.sleep(forTimeInterval: 0.8)
    }

    /// Reads an on/off control's state. iPad switches report "1" or "0".
    static func isOn(_ element: XCUIElement) -> Bool {
        if let number = element.value as? NSNumber { return number.intValue == 1 }
        return (element.value as? String) == "1"
    }
}
