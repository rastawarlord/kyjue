import Foundation
import SwiftData
import os

/// Records an agent's heartbeat: a timestamped activity entry on the item it is working.
/// The Agents screen and AgentHeartbeat read these entries to show live or silent.
@MainActor
enum HeartbeatReporter {
    static let field = "heartbeat"
    private static let logger = Logger(subsystem: "org.kyjue", category: "heartbeat")

    /// Writes one check-in for `agent` on `item`. Returns the entry so callers can show it.
    @discardableResult
    static func checkIn(agent: String, on item: WorkItem, at date: Date = .now, context: ModelContext) -> ActivityLog? {
        let name = agent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let entry = ActivityLog(field: field, oldValue: "", newValue: "checked in", author: name)
        entry.timestamp = date
        entry.item = item
        context.insert(entry)
        do {
            try context.save()
        } catch {
            logger.error("Heartbeat for \(name, privacy: .public) was not saved: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        return entry
    }
}
