import XCTest
import SwiftData
@testable import Kyjue

/// The heartbeat reporter writes an entry that the heartbeat rules can read back.
@MainActor
final class HeartbeatReporterTests: XCTestCase {
    func testCheckInWritesAnEntryAuthoredByTheAgentOnTheItem() throws {
        let container = try TestSupport.makeContainer()
        let context = container.mainContext
        let item = WorkItem(itemKey: "KJU-90", numericId: 90, summary: "Build report", status: .inProgress, assignee: "build-agent")
        context.insert(item)
        let when = Date(timeIntervalSince1970: 1_800_000_000)
        let entry = try XCTUnwrap(HeartbeatReporter.checkIn(agent: "build-agent", on: item, at: when, context: context))
        XCTAssertEqual(entry.author, "build-agent")
        XCTAssertEqual(entry.field, HeartbeatReporter.field)
        XCTAssertEqual(AgentHeartbeat.lastReport(of: "build-agent", in: [item]), when)
    }

    func testCheckInDoesNothingWhenTheAgentNameIsBlank() throws {
        let container = try TestSupport.makeContainer()
        let context = container.mainContext
        let item = WorkItem(itemKey: "KJU-91", numericId: 91, summary: "Idle", status: .todo, assignee: "")
        context.insert(item)
        XCTAssertNil(HeartbeatReporter.checkIn(agent: "   ", on: item, context: context))
        XCTAssertTrue(item.activityLogs.isEmpty)
    }
}
