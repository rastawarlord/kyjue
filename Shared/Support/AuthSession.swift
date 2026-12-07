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
        DiagnosticsLog.shared.info("auth", "Signed in as \(user.username)")
        AppearanceStore.shared.adoptUserTextSizes(user.textSizesJSON)
        // Item history and comments use this name as their author.
        UserDefaults.standard.set(user.displayName, forKey: "kyjue.currentUser")
        #if os(iOS)
        OrientationLock.apply(OrientationLock(rawValue: user.orientationLock) ?? .automatic)
        #endif
    }

    func signOut() {
        DiagnosticsLog.shared.info("auth", "Signed out \(current?.username ?? "no user")")
        current = nil
        AppearanceStore.shared.adoptUserTextSizes("")
        #if os(iOS)
        OrientationLock.apply(.automatic)
        #endif
    }
}
