import Foundation

/// Pure rules for the iPhone activity feed: ordering, the cap, heartbeat filtering, and agent labels.
@MainActor
enum ActivityFeedRules {
    /// The most entries the feed shows.
    static let maximumEntries = 200

    /// Newest first, capped at `maximumEntries`. Heartbeat entries are dropped when `hideHeartbeats` is true.
    static func entries(from logs: [ActivityLog], hideHeartbeats: Bool) -> [ActivityLog] {
        let visible = hideHeartbeats ? logs.filter { $0.field != HeartbeatReporter.field } : logs
        return Array(visible.sorted { $0.timestamp > $1.timestamp }.prefix(maximumEntries))
    }

    /// True when `author` matches the display name or username of an account with the AI agent role.
    static func isAgent(_ author: String, users: [AppUser]) -> Bool {
        let name = author.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return false }
        return users.contains { $0.role == .agent && ($0.displayName == name || $0.username == name) }
    }
}
