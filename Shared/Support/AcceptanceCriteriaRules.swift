import Foundation

/// Acceptance criteria rules. Every ticket needs them for each issue raised, so a card with none
/// shows an "AC" badge. The badge and its tooltip explain the short label.
enum AcceptanceCriteriaRules {
    /// True when the criteria text is empty or only spaces.
    static func isMissing(_ criteria: String) -> Bool {
        criteria.trimmed.isEmpty
    }

    /// How many items have no acceptance criteria.
    static func missingCount(in items: [WorkItem]) -> Int {
        items.filter { isMissing($0.acceptanceCriteria) }.count
    }
}
