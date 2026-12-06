import XCTest
import SwiftData
@testable import Kyjue

@MainActor
final class ArchiveRetentionTests: XCTestCase {

    /// Literal calendar date at noon local time, so the expected values do not come from the code under test.
    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var parts = DateComponents()
        parts.year = year
        parts.month = month
        parts.day = day
        parts.hour = 12
        return Calendar.current.date(from: parts)!
    }

    /// An archived item in a sprint with the given close and end dates, inside a PI that starts at `piStart`.
    private func makeArchivedItem(closedAt: Date?, endDate: Date, piStart: Date?) throws -> WorkItem {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context)
        let item = WorkItemService.createItem(in: project, type: .task, summary: "Retention check", context: context)
        item.archived = true
        let sprint = Sprint(name: "Sprint 1", startDate: date(2026, 1, 1))
        sprint.endDate = endDate
        sprint.closedAt = closedAt
        sprint.state = .closed
        sprint.project = project
        context.insert(sprint)
        if let piStart {
            let program = ProgramIncrement(name: "PI 1", startDate: piStart)
            context.insert(program)
            sprint.program = program
        }
        item.sprint = sprint
        return item
    }

    func testExpiryIsProgramIncrementEndWhenThePIEndsBeforeSprintCloseAddedToNinetyDays() throws {
        // PI starts 1 Jan 2026 and ends 1 Apr 2026. Sprint closed 1 Feb 2026 plus 90 days is 2 May 2026.
        let item = try makeArchivedItem(closedAt: date(2026, 2, 1), endDate: date(2026, 2, 15), piStart: date(2026, 1, 1))
        XCTAssertEqual(ArchiveRetentionRules.expiryDate(for: item), date(2026, 4, 1))
    }

    func testExpiryIsSprintCloseAddedToNinetyDaysWhenItComesBeforeTheProgramIncrementEnd() throws {
        // PI starts 1 Jun 2026 and ends 30 Aug 2026. Sprint closed 1 Feb 2026 plus 90 days is 2 May 2026.
        let item = try makeArchivedItem(closedAt: date(2026, 2, 1), endDate: date(2026, 2, 15), piStart: date(2026, 6, 1))
        XCTAssertEqual(ArchiveRetentionRules.expiryDate(for: item), date(2026, 5, 2))
    }

    func testExpiryUsesClosedAtInsteadOfEndDateWhenTheSprintHasBeenClosed() throws {
        // closedAt 1 Feb 2026 gives 2 May 2026. The end date 1 Mar 2026 would give 30 May 2026.
        let item = try makeArchivedItem(closedAt: date(2026, 2, 1), endDate: date(2026, 3, 1), piStart: date(2026, 6, 1))
        XCTAssertEqual(ArchiveRetentionRules.expiryDate(for: item), date(2026, 5, 2))
    }

    func testExpiryFallsBackToSprintEndDateWhenTheSprintHasNoClosedAtDate() throws {
        // No closedAt, so end date 15 Feb 2026 plus 90 days is 16 May 2026.
        let item = try makeArchivedItem(closedAt: nil, endDate: date(2026, 2, 15), piStart: date(2026, 6, 1))
        XCTAssertEqual(ArchiveRetentionRules.expiryDate(for: item), date(2026, 5, 16))
    }

    func testArchivedItemWithNoSprintNeverExpiresEvenFarInTheFuture() throws {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context)
        let item = WorkItemService.createItem(in: project, type: .task, summary: "No sprint", context: context)
        item.archived = true
        XCTAssertNil(ArchiveRetentionRules.expiryDate(for: item))
        XCTAssertFalse(ArchiveRetentionRules.isExpired(item, now: date(2100, 1, 1)))
    }

    func testIsExpiredIsFalseOneSecondBeforeTheExpiryDate() throws {
        // Expiry is 2 May 2026 at noon.
        let item = try makeArchivedItem(closedAt: date(2026, 2, 1), endDate: date(2026, 2, 15), piStart: date(2026, 6, 1))
        XCTAssertFalse(ArchiveRetentionRules.isExpired(item, now: date(2026, 5, 2).addingTimeInterval(-1)))
    }

    func testIsExpiredIsTrueExactlyOnTheExpiryDate() throws {
        // Expiry is 2 May 2026 at noon.
        let item = try makeArchivedItem(closedAt: date(2026, 2, 1), endDate: date(2026, 2, 15), piStart: date(2026, 6, 1))
        XCTAssertTrue(ArchiveRetentionRules.isExpired(item, now: date(2026, 5, 2)))
    }
}
