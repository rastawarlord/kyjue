#if DEBUG
import Foundation
import SwiftData
import OSLog

/// Debug-only mode for the UI tests. Enabled only by the launch argument `-kyjueUITestMode YES`.
/// - Uses a temporary in-memory store, so the tests never read or change the real Kyjue data.
/// - Creates one test Administrator. The tests then sign in through the normal login screen.
/// - This whole file is compiled out of Release builds.
enum UITestMode {
    static let username = "uitest-admin"
    static let password = "UITest-Pass-2026"

    private static let log = Logger(subsystem: "org.kyjue", category: "uitest")

    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: "kyjueUITestMode")
    }

    @MainActor
    static func seedTestAdministrator(in context: ModelContext) {
        do {
            _ = try AuthService.createAccount(
                username: username, displayName: "UI Test Admin", role: .administrator,
                secret: password, confirmation: password, by: nil, context: context
            )
            try context.save()
        } catch {
            log.error("Could not create the UI test administrator: \(error.localizedDescription, privacy: .public)")
        }
    }
}
#endif
