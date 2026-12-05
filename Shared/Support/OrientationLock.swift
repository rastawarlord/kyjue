import Foundation

#if os(iOS)
import UIKit

/// The rotation lock an account chooses on iPad: follow the device, or stay in one orientation.
enum OrientationLock: String, CaseIterable, Identifiable, Sendable {
    case automatic
    case portrait
    case landscape

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: "Automatic"
        case .portrait: "Portrait"
        case .landscape: "Landscape"
        }
    }

    var mask: UIInterfaceOrientationMask {
        switch self {
        case .automatic: .all
        case .portrait: .portrait
        case .landscape: .landscape
        }
    }

    /// The lock in effect now. The app delegate reads it when iOS asks which orientations are allowed.
    @MainActor
    static var current: OrientationLock = .automatic

    /// Applies a lock to the window now and remembers it for the app delegate.
    @MainActor
    static func apply(_ lock: OrientationLock) {
        current = lock
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: lock.mask))
        scene.windows.first?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    }
}

/// Tells iPadOS which orientations the app allows, so the account's lock is honored.
final class KyjueAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationLock.current.mask
    }
}
#endif
