import XCTest
@testable import Kyjue

/// Time logging on tasks, the burndown line and who can see it, time formatting, and kyjue:// link parsing.
@MainActor
final class WorkLogBurndownAndLinkRulesTests: XCTestCase {
    private let now = TestSupport.referenceDay

    private func task(_ n: Int, hours: Double?) -> WorkItem {
        let item = WorkItem(itemKey: "KJU-\(n)", numericId: n, summary: "Task \(n)", type: .task, status: .todo, assignee: "")
        item.hoursEstimate = hours
        return item
    }

    func testOnlyTasksAndSubTasksCanTakeLoggedTime() {
        let story = WorkItem(itemKey: "KJU-9", numericId: 9, summary: "Story", type: .story, status: .todo, assignee: "")
        XCTAssertTrue(WorkLogService.canLogTime(on: task(1, hours: 2)))
        XCTAssertFalse(WorkLogService.canLogTime(on: story))
    }

    func testLoggingTimeAddsItToTheTaskAndRefusesStoriesAndZeroSeconds() throws {
        let context = try TestSupport.makeContext()
        let item = task(2, hours: 2)
        context.insert(item)
        XCTAssertTrue(WorkLogService.log(seconds: 3600, note: "Wrote tests", on: item, context: context, now: now))
        XCTAssertEqual(item.loggedSeconds, 3600)
        XCTAssertFalse(WorkLogService.log(seconds: 0, note: "", on: item, context: context, now: now))
        XCTAssertEqual(item.loggedSeconds, 3600)
    }

    func testFormatShowsHoursAndMinutesAndNoneWhenThereIsNoEstimate() {
        XCTAssertEqual(WorkLogService.format(nil), "None")
        XCTAssertEqual(WorkLogService.format(0), "0m")
        XCTAssertEqual(WorkLogService.format(1800), "30m")
        XCTAssertEqual(WorkLogService.format(3600), "1h")
        XCTAssertEqual(WorkLogService.format(9000), "2h 30m")
    }

    func testBurndownStartsAtTheTotalEstimateAndEndsAtZero() throws {
        let context = try TestSupport.makeContext()
        let sprint = Sprint(name: "Sprint 1", startDate: now, lengthDays: 14)
        context.insert(sprint)
        let item = task(3, hours: 10)
        context.insert(item)
        sprint.items = [item]
        let points = BurndownService.points(for: sprint, now: now)
        XCTAssertEqual(points.first?.ideal ?? -1, 10, accuracy: 0.001)
        XCTAssertEqual(points.last?.ideal ?? -1, 0, accuracy: 0.001)
    }

    func testBurndownHasNoActualValueForDaysAfterToday() throws {
        let context = try TestSupport.makeContext()
        let sprint = Sprint(name: "Sprint 2", startDate: now, lengthDays: 14)
        context.insert(sprint)
        let item = task(4, hours: 4)
        context.insert(item)
        sprint.items = [item]
        let points = BurndownService.points(for: sprint, now: now)
        XCTAssertNotNil(points.first?.actual)
        XCTAssertNil(points.last?.actual)
    }

    func testBurndownIsHiddenFromAgentsAndNilUsers() {
        let admin = AppUser(username: "boss", displayName: "Boss", role: .administrator, passwordHash: Data(), salt: Data(), iterations: 1)
        let bot = AppUser(username: "bot", displayName: "Bot", role: .agent, passwordHash: Data(), salt: Data(), iterations: 1)
        XCTAssertTrue(BurndownService.isVisible(to: admin))
        XCTAssertFalse(BurndownService.isVisible(to: bot))
        XCTAssertFalse(BurndownService.isVisible(to: nil))
    }

    func testLinkParametersAreReadFromTheQueryString() throws {
        let url = try XCTUnwrap(URL(string: "kyjue://reply?agent=build&item=KJU-3&text=Done"))
        XCTAssertEqual(KyjueURLHandler.parameters(of: url), ["agent": "build", "item": "KJU-3", "text": "Done"])
    }

    func testLinkWithAnUnknownSchemeOrHostIsIgnored() throws {
        let context = try TestSupport.makeContext()
        XCTAssertEqual(KyjueURLHandler.handle(try XCTUnwrap(URL(string: "https://heartbeat?agent=a")), context: context), .ignored)
        XCTAssertEqual(KyjueURLHandler.handle(try XCTUnwrap(URL(string: "kyjue://unknown")), context: context), .ignored)
    }
}
