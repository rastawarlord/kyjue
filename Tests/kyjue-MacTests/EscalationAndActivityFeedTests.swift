import XCTest
@testable import Kyjue

/// Escalation of long blocks, and the activity feed's ordering, cap, heartbeat filter, and agent labels.
@MainActor
final class EscalationAndActivityFeedTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func statusLog(to value: String, at timestamp: Date) -> ActivityLog {
        let entry = ActivityLog(field: "Status", oldValue: "In Progress", newValue: value, author: "rasta")
        entry.timestamp = timestamp
        return entry
    }

    private func logEntry(field: String, at timestamp: Date) -> ActivityLog {
        let entry = ActivityLog(field: field, oldValue: "", newValue: "x", author: "rasta")
        entry.timestamp = timestamp
        return entry
    }

    func testBlockedSinceReturnsTheNewestMoveToBlockedIgnoringOtherStatuses() throws {
        let context = try TestSupport.makeContext()
        let item = WorkItem(itemKey: "KJU-1", numericId: 1, summary: "Stuck", status: .blocked, assignee: "")
        context.insert(item)
        let older = now.addingTimeInterval(-3 * 3600)
        let newer = now.addingTimeInterval(-1 * 3600)
        item.activityLogs = [
            statusLog(to: "Blocked", at: older),
            statusLog(to: "Blocked", at: newer),
            statusLog(to: "Review", at: now.addingTimeInterval(-10))
        ]
        XCTAssertEqual(EscalationRules.blockedSince(item: item), newer)
    }

    func testBlockedSinceIsNilWhenTheStatusWasNeverChangedToBlocked() throws {
        let context = try TestSupport.makeContext()
        let item = WorkItem(itemKey: "KJU-2", numericId: 2, summary: "Set directly", status: .blocked, assignee: "")
        context.insert(item)
        XCTAssertNil(EscalationRules.blockedSince(item: item))
    }

    func testItemEscalatesExactlyAtTheTwentyFourHourThreshold() {
        XCTAssertTrue(EscalationRules.isEscalated(since: now.addingTimeInterval(-24 * 3600), now: now))
        XCTAssertFalse(EscalationRules.isEscalated(since: now.addingTimeInterval(-24 * 3600 + 1), now: now))
    }

    func testBlockLabelShowsHoursUnderADayAndDaysAfterwards() {
        XCTAssertEqual(EscalationRules.label(since: now.addingTimeInterval(-30 * 60), now: now), "Blocked <1 hr")
        XCTAssertEqual(EscalationRules.label(since: now.addingTimeInterval(-2 * 3600), now: now), "Blocked 2 hr")
        XCTAssertEqual(EscalationRules.label(since: now.addingTimeInterval(-24 * 3600), now: now), "Blocked 1 day")
        XCTAssertEqual(EscalationRules.label(since: now.addingTimeInterval(-48 * 3600), now: now), "Blocked 2 days")
        XCTAssertEqual(EscalationRules.label(since: nil, now: now), "Blocked (since unknown)")
    }

    func testFeedListsNewestEntriesFirst() {
        let older = logEntry(field: "Title", at: now.addingTimeInterval(-600))
        let newer = logEntry(field: "Title", at: now)
        let feed = ActivityFeedRules.entries(from: [older, newer], hideHeartbeats: false)
        XCTAssertEqual(feed.map(\.timestamp), [now, now.addingTimeInterval(-600)])
    }

    func testFeedHidesHeartbeatsOnlyWhenTheFlagIsOn() {
        let heartbeat = logEntry(field: HeartbeatReporter.field, at: now)
        let edit = logEntry(field: "Title", at: now.addingTimeInterval(-60))
        XCTAssertEqual(ActivityFeedRules.entries(from: [heartbeat, edit], hideHeartbeats: true).count, 1)
        XCTAssertEqual(ActivityFeedRules.entries(from: [heartbeat, edit], hideHeartbeats: false).count, 2)
    }

    func testFeedKeepsOnlyTheNewestTwoHundredEntries() {
        let logs = (0..<(ActivityFeedRules.maximumEntries + 25)).map { i in
            logEntry(field: "Title", at: now.addingTimeInterval(TimeInterval(i)))
        }
        let feed = ActivityFeedRules.entries(from: logs, hideHeartbeats: false)
        XCTAssertEqual(feed.count, ActivityFeedRules.maximumEntries)
        XCTAssertEqual(feed.first?.timestamp, now.addingTimeInterval(TimeInterval(logs.count - 1)))
    }

    func testAuthorIsAnAgentOnlyWhenTheNameMatchesAnAgentAccount() {
        let bot = AppUser(username: "buildbot", displayName: "Build Bot", role: .agent, passwordHash: Data(), salt: Data(), iterations: 1)
        let person = AppUser(username: "rasta", displayName: "Rasta", role: .user, passwordHash: Data(), salt: Data(), iterations: 1)
        let users = [bot, person]
        XCTAssertTrue(ActivityFeedRules.isAgent("Build Bot", users: users))
        XCTAssertTrue(ActivityFeedRules.isAgent("  buildbot  ", users: users))
        XCTAssertFalse(ActivityFeedRules.isAgent("Rasta", users: users))
        XCTAssertFalse(ActivityFeedRules.isAgent("   ", users: users))
    }
}
