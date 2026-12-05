import Foundation
import SwiftData

/// Creates and removes "blocks" dependencies, refusing self-links, duplicates, and cycles.
@MainActor
enum DependencyService {
    enum LinkError: LocalizedError {
        case sameItem
        case duplicate
        case cycle

        var errorDescription: String? {
            switch self {
            case .sameItem: "An item cannot depend on itself."
            case .duplicate: "That dependency already exists."
            case .cycle: "That dependency would create a loop: the two items already depend on each other through other items."
            }
        }
    }

    static func addBlocking(blocker: WorkItem, blocked: WorkItem, context: ModelContext) throws {
        guard blocker.id != blocked.id else { throw LinkError.sameItem }
        let exists = blocker.outgoingLinks.contains { $0.type == .blocks && $0.target?.id == blocked.id }
        guard !exists else { throw LinkError.duplicate }
        guard !reaches(from: blocked, to: blocker) else { throw LinkError.cycle }

        let link = WorkItemLink(type: .blocks, source: blocker, target: blocked)
        context.insert(link)
        WorkItemService.record(field: "Blocks", from: "", to: blocked.itemKey, on: blocker, context: context)
        WorkItemService.record(field: "Blocked by", from: "", to: blocker.itemKey, on: blocked, context: context)
    }

    static func remove(_ link: WorkItemLink, context: ModelContext) {
        if let source = link.source, let target = link.target, link.type == .blocks {
            WorkItemService.record(field: "Blocks", from: target.itemKey, to: "removed", on: source, context: context)
            WorkItemService.record(field: "Blocked by", from: source.itemKey, to: "removed", on: target, context: context)
        }
        context.delete(link)
    }

    /// True when `goal` can be reached from `start` by following "blocks" links.
    static func reaches(from start: WorkItem, to goal: WorkItem) -> Bool {
        var stack = [start]
        var seen = Set<UUID>()
        while let current = stack.popLast() {
            if current.id == goal.id { return true }
            guard seen.insert(current.id).inserted else { continue }
            stack += current.outgoingLinks.filter { $0.type == .blocks }.compactMap(\.target)
        }
        return false
    }
}
