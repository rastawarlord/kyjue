#if os(iOS) || os(watchOS)
import Foundation
import WatchConnectivity
import UserNotifications
#if os(watchOS)
import WatchKit
#endif

/// Sends the iPhone's blocked items to the paired Watch with WatchConnectivity (free Apple framework).
/// Uses only the latest application context. The Watch never blocks on it, and the phone never waits for it.
@MainActor
final class BlockedItemsBridge: NSObject {
    static let shared = BlockedItemsBridge()

    func activate() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    /// Replaces the Watch's blocked list. Failures are ignored: the phone keeps working without a Watch.
    func publish(_ items: [BlockedItemSnapshot]) {
        guard WCSession.isSupported(), let data = BlockedSnapshotCoding.encode(items) else { return }
        try? WCSession.default.updateApplicationContext([BlockedSnapshotCoding.contextKey: data])
    }
}

extension BlockedItemsBridge: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}

    #if os(iOS)
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    #endif

    #if os(watchOS)
    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let data = applicationContext[BlockedSnapshotCoding.contextKey] as? Data
        Task { @MainActor in BlockedWatchFeed.shared.receive(BlockedSnapshotCoding.decode(data)) }
    }
    #endif
}

#if os(watchOS)
/// The Watch's view of the blocked items. Each newly blocked item plays a haptic and posts a notification.
@MainActor
@Observable
final class BlockedWatchFeed {
    static let shared = BlockedWatchFeed()
    private(set) var items: [BlockedItemSnapshot] = []
    private var hasReceived = false

    func start() {
        BlockedItemsBridge.shared.activate()
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func receive(_ newItems: [BlockedItemSnapshot]) {
        let fresh = BlockedSnapshotCoding.newlyBlocked(previous: items, current: newItems)
        items = newItems
        // The first list after install is shown without an alert, so old blocks do not all ring at once.
        guard hasReceived else { hasReceived = true; return }
        guard let first = fresh.first else { return }
        WKInterfaceDevice.current().play(.notification)
        let content = UNMutableNotificationContent()
        content.title = "Blocked: \(first.key)"
        content.body = fresh.count == 1 ? first.summary : "\(fresh.count) items are blocked"
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: first.id, content: content, trigger: nil))
    }
}
#endif
#endif
