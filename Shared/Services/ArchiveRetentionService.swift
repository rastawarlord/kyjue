import Foundation
import SwiftData
import OSLog

/// Permanently deletes archived items whose retention has expired (see `ArchiveRetentionRules`).
/// Runs when the Mac app starts and when the Administrator panel opens.
@MainActor
enum ArchiveRetentionService {
    private static let log = Logger(subsystem: "org.kyjue", category: "retention")

    /// Deletes every expired archived item and returns how many expired. Each item is deleted through
    /// `modelContext.delete`, so its cascade rules remove its children. Only the top-most expired item is
    /// deleted directly, so an expired child is not deleted twice. One permanent Change History entry is
    /// recorded when at least one item was deleted.
    @discardableResult
    static func purgeExpired(context: ModelContext, now: Date = .now, actor: String) throws -> Int {
        let archived = try context.fetch(FetchDescriptor<WorkItem>(predicate: #Predicate { $0.archived }))
        let expired = archived.filter { ArchiveRetentionRules.isExpired($0, now: now) }
        guard !expired.isEmpty else { return 0 }

        let expiredIDs = Set(expired.map(\.persistentModelID))
        for item in expired where !hasExpiredAncestor(item, expiredIDs: expiredIDs) {
            context.delete(item)
        }
        try context.save()

        ChangeHistory.shared.recordPermanent("Deleted \(expired.count) archived items after retention", actor: actor)
        log.info("Retention purge deleted \(expired.count, privacy: .public) archived items")
        return expired.count
    }

    /// Launch entry point. Errors are logged, not shown, because nothing is waiting on this call.
    static func purgeAtLaunch(context: ModelContext) {
        do {
            try purgeExpired(context: context, actor: "System")
        } catch {
            log.error("Retention purge at launch failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// True when a parent of `item` is also expired, so the cascade rule already removes `item`.
    private static func hasExpiredAncestor(_ item: WorkItem, expiredIDs: Set<PersistentIdentifier>) -> Bool {
        var ancestor = item.parent
        while let current = ancestor {
            if expiredIDs.contains(current.persistentModelID) { return true }
            ancestor = current.parent
        }
        return false
    }
}
