import Foundation
import Observation

/// The signed-in account. Shared by the main window and the Settings window.
@MainActor
@Observable
final class AuthSession {
    static let shared = AuthSession()

    private(set) var current: AppUser?

    func begin(_ user: AppUser) {
        current = user
        // Item history and comments use this name as their author.
        UserDefaults.standard.set(user.displayName, forKey: "kyjue.currentUser")
    }

    func signOut() {
        current = nil
    }
}
