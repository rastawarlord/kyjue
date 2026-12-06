import Foundation

/// Pure rules for escalating work that has stayed blocked too long.
enum EscalationRules {
    /// A blocked item turns red once it has been blocked this long.
    static let escalationThreshold: TimeInterval = 24 * 60 * 60

    /// When the item last became Blocked: the newest Status change to "Blocked". Nil when no such entry exists,
    /// for example when the status was set directly.
    static func blockedSince(item: WorkItem) -> Date? {
        item.activityLogs
            .filter { $0.field == "Status" && $0.newValue == "Blocked" }
            .map(\.timestamp)
            .max()
    }

    /// True when the item has been blocked at least the threshold.
    static func isEscalated(since: Date, now: Date = .now) -> Bool {
        now.timeIntervalSince(since) >= escalationThreshold
    }

    /// "Blocked 2 hr", "Blocked 1 day", or "Blocked (since unknown)" when `since` is nil.
    static func label(since: Date?, now: Date = .now) -> String {
        guard let since else { return "Blocked (since unknown)" }
        let hours = max(0, Int(now.timeIntervalSince(since) / 3600))
        if hours < 1 { return "Blocked <1 hr" }
        if hours < 24 { return "Blocked \(hours) hr" }
        let days = hours / 24
        return "Blocked \(days) \(days == 1 ? "day" : "days")"
    }
}
