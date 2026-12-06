import Foundation

/// Agent heartbeat: when each agent last changed something, and whether it has gone quiet.
/// Prototype for the iPhone Agents screen. Reads the activity log only, so it needs no new data.
enum AgentHeartbeat {
    /// After this long with no change, an agent is shown as silent (amber).
    static let silentAfter: TimeInterval = 2 * 60 * 60

    /// The newest activity-log entry written by this author across the items, or nil if none.
    static func lastReport(of author: String, in items: [WorkItem]) -> Date? {
        items.flatMap(\.activityLogs)
            .filter { $0.author == author }
            .map(\.timestamp)
            .max()
    }

    /// True when the agent has never reported, or its last report is older than the threshold.
    static func isSilent(lastReport: Date?, now: Date, threshold: TimeInterval = silentAfter) -> Bool {
        guard let lastReport else { return true }
        return now.timeIntervalSince(lastReport) > threshold
    }
}
