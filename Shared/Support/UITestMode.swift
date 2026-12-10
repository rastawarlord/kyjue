#if DEBUG
import Foundation
import SwiftData

/// Debug-only test mode, compiled out of Release builds.
/// Launch with `-kyjueUITestMode YES` to use an in-memory store and a test administrator
/// (`uitest-admin`). Nothing is saved to disk in this mode.
enum UITestMode {
    static let username = "uitest-admin"
    static let password = "UITest-Pass-2026"

    static var isEnabled: Bool {
        UserDefaults.standard.string(forKey: "kyjueUITestMode") == "YES"
    }

    /// Creates the test administrator in an empty store. Safe to call on every launch.
    @MainActor
    static func seedAdministrator(in context: ModelContext) {
        guard !AuthService.hasAccounts(in: context) else { return }
        _ = try? AuthService.createAccount(
            username: username,
            displayName: "UI Test Admin",
            role: .administrator,
            secret: password,
            confirmation: password,
            by: nil,
            context: context
        )
        try? context.save()
    }
}
#endif
