import Foundation

/// Pure rules for the iPhone "Needs You" and "Agents" screens, and for the Watch blocked alert.
enum AgentBoardRules {
    /// Work that needs a person: blocked items, and items waiting in Review for approval.
    static func needsYou(_ items: [WorkItem]) -> [WorkItem] {
        items.filter { $0.status == .blocked || $0.status == .review }
            .sorted { $0.numericId < $1.numericId }
    }

    /// Open work grouped by assignee. Blocked items sort first inside each group. Unassigned work comes last.
    static func openByAssignee(_ items: [WorkItem]) -> [(name: String, items: [WorkItem])] {
        let open = items.filter { $0.status != .done }
        let names = Set(open.map { $0.assignee.trimmed })
        return names.sorted { a, b in
            if a.isEmpty != b.isEmpty { return b.isEmpty }
            return a.localizedCaseInsensitiveCompare(b) == .orderedAscending
        }.map { name in
            let members = open.filter { $0.assignee.trimmed == name }
                .sorted { lhs, rhs in
                    let lb = lhs.status == .blocked, rb = rhs.status == .blocked
                    return lb != rb ? lb : lhs.numericId < rhs.numericId
                }
            return (name: name, items: members)
        }
    }
}

/// One blocked item, as the iPhone sends it to the Watch.
struct BlockedItemSnapshot: Codable, Equatable, Sendable, Identifiable {
    let id: String
    let key: String
    let summary: String
}

/// Encodes and decodes the blocked-item list for WatchConnectivity.
enum BlockedSnapshotCoding {
    static let contextKey = "blockedItems"

    static func encode(_ items: [BlockedItemSnapshot]) -> Data? {
        try? JSONEncoder().encode(items)
    }

    static func decode(_ data: Data?) -> [BlockedItemSnapshot] {
        guard let data else { return [] }
        return (try? JSONDecoder().decode([BlockedItemSnapshot].self, from: data)) ?? []
    }

    /// Blocked items from the given items, as snapshots.
    static func snapshot(of items: [WorkItem]) -> [BlockedItemSnapshot] {
        items.filter { $0.status == .blocked }
            .sorted { $0.numericId < $1.numericId }
            .map { BlockedItemSnapshot(id: $0.id.uuidString, key: $0.itemKey, summary: $0.summary) }
    }

    /// Items that were not blocked in the previous snapshot. These trigger an alert.
    static func newlyBlocked(previous: [BlockedItemSnapshot], current: [BlockedItemSnapshot]) -> [BlockedItemSnapshot] {
        let seen = Set(previous.map(\.id))
        return current.filter { !seen.contains($0.id) }
    }
}
