import Foundation

/// A Bug may outlast its sprint, but not its program increment (PI) (owner decision, 2026-12-06).
/// An open Bug that is still open when its PI ends must become a Feature Request through the normal Agile process.
/// These rules only report the breach. They never change a ticket.
enum BugPersistenceRules {
    /// True when an open Bug must be converted: it belongs to a PI and that PI has ended while the Bug is still open.
    /// - Parameters:
    ///   - isOpen: whether the Bug is open work (To Do, Blocked, In Progress, Review).
    ///   - createdAt: when the Bug was created. When nil, `piStart` is used as the start instead.
    ///   - piStart: the PI's start date. Used only when `createdAt` is nil.
    ///   - piEnd: the PI's `endDate`, which is exclusive (the first day after the PI). Nil means the Bug is not in a PI, so the rule does not apply.
    ///   - now: the moment to check against. Defaults to the current time.
    /// - Returns: true only when the Bug started before the PI ended and `now` is at or after `piEnd`.
    static func mustConvert(
        isOpen: Bool,
        createdAt: Date?,
        piStart: Date?,
        piEnd: Date?,
        now: Date = .now
    ) -> Bool {
        guard isOpen, let piEnd else { return false }
        // A Bug created on or after the PI ended was never part of that PI.
        if let start = createdAt ?? piStart, start >= piEnd {
            return false
        }
        return now >= piEnd
    }

    /// Applies the rule to a stored work item. Only Bugs in a sprint that belongs to a PI can breach it.
    static func breaches(_ item: WorkItem, now: Date = .now) -> Bool {
        guard item.type == .bug else { return false }
        let program = item.sprint?.program
        return mustConvert(
            isOpen: item.status.isOpen,
            createdAt: item.createdAt,
            piStart: program?.startDate,
            piEnd: program?.endDate,
            now: now
        )
    }
}
