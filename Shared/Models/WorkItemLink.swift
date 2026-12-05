import Foundation
import SwiftData

enum WorkItemLinkType: String, Codable, CaseIterable, Identifiable, Sendable, CustomStringConvertible {
    case blocks, relatesTo, duplicates, clones, causes

    var id: String { rawValue }

    var description: String {
        switch self {
        case .blocks: "Blocks"
        case .relatesTo: "Relates to"
        case .duplicates: "Duplicates"
        case .clones: "Clones"
        case .causes: "Causes"
        }
    }
}

/// A directed relationship. For `.blocks`, `source` must finish before `target` can start.
@Model
final class WorkItemLink {
    @Attribute(.unique) var id: UUID
    var type: WorkItemLinkType
    var createdAt: Date
    var source: WorkItem?
    var target: WorkItem?

    init(type: WorkItemLinkType, source: WorkItem, target: WorkItem) {
        self.id = UUID()
        self.type = type
        self.createdAt = .now
        self.source = source
        self.target = target
    }
}

/// Scheduling and dependency rules used by the timeline.
enum DependencyRules {
    /// The blocker has not finished, and the blocked item starts before the blocker ends.
    static func isConflict(blocker: WorkItem, blocked: WorkItem) -> Bool {
        guard blocker.status != .done,
              let blockedStart = blocked.targetStart,
              let blockerEnd = blocker.targetEnd else { return false }
        return blockedStart < blockerEnd
    }

    /// Open items that block this one.
    static func openBlockers(of item: WorkItem) -> [WorkItem] {
        item.incomingLinks
            .filter { $0.type == .blocks }
            .compactMap(\.source)
            .filter { $0.status != .done }
    }
}
