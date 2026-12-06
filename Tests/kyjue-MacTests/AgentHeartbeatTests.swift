import XCTest
@testable import Kyjue

/// Heartbeat rules: when an agent last reported, and when it counts as silent.
final class AgentHeartbeatTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func log(by author: String, minutesAgo: Double) -> ActivityLog {
        let entry = ActivityLog(field: "status", oldValue: "To Do", newValue: "In Progress", author: author)
        entry.timestamp = now.addingTimeInterval(-minutesAgo * 60)
        return entry
    }

    private func item(_ n: Int, logs: [ActivityLog]) -> WorkItem {
        let item = WorkItem(itemKey: "KJU-\(n)", numericId: n, summary: "Item \(n)", status: .inProgress, assignee: "")
        item.activityLogs = logs
        return item
    }

    func testLastReportReturnsNewestEntryWrittenByTheNamedAgent() {
        let items = [
            item(1, logs: [log(by: "build-agent", minutesAgo: 30), log(by: "build-agent", minutesAgo: 5)]),
            item(2, logs: [log(by: "review-agent", minutesAgo: 1)]),
        ]
        let last = AgentHeartbeat.lastReport(of: "build-agent", in: items)
        XCTAssertEqual(last, now.addingTimeInterval(-5 * 60))
    }

    func testLastReportIgnoresEntriesWrittenByOtherAuthors() {
        let items = [item(1, logs: [log(by: "review-agent", minutesAgo: 1)])]
        XCTAssertNil(AgentHeartbeat.lastReport(of: "build-agent", in: items))
    }

    func testAgentWithNoReportsIsSilentWhenNoTimestampExists() {
        XCTAssertTrue(AgentHeartbeat.isSilent(lastReport: nil, now: now))
    }

    func testAgentReportingWithinTheThresholdIsNotSilent() {
        let recent = now.addingTimeInterval(-30 * 60)
        XCTAssertFalse(AgentHeartbeat.isSilent(lastReport: recent, now: now))
    }

    func testAgentWithoutReportingPastTheThresholdIsSilent() {
        let stale = now.addingTimeInterval(-(AgentHeartbeat.silentAfter + 60))
        XCTAssertTrue(AgentHeartbeat.isSilent(lastReport: stale, now: now))
    }
}
