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
        AppearanceStore.shared.adoptUserTextSizes(user.textSizesJSON)
        // Item history and comments use this name as their author.
        UserDefaults.standard.set(user.displayName, forKey: "kyjue.currentUser")
        #if os(iOS)
        OrientationLock.apply(OrientationLock(rawValue: user.orientationLock) ?? .automatic)
        #endif
    }

    func signOut() {
        current = nil
        AppearanceStore.shared.adoptUserTextSizes("")
        #if os(iOS)
        OrientationLock.apply(.automatic)
        #endif
    }
}
