import XCTest
import SwiftData
@testable import Kyjue

@MainActor
final class SprintAndDependencyTests: XCTestCase {
        private let now = TestSupport.referenceDay

    /// A fresh store and project for each test, built on the main actor.
    private func makeFixture() throws -> (ModelContext, Project) {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context)
        UserDefaults.standard.removeObject(forKey: "kyjue.currentUser")
        return (context, project)
    }

    // MARK: - Cadence

    func testSprintLastFourteenDaysAndProgramIncrementNinetyDays() throws {
        let (context, project) = try makeFixture()
        XCTAssertEqual(SprintCadence.sprintLengthDays, 14)
        XCTAssertEqual(SprintCadence.piLengthDays, 90)
        let program = ProgramIncrement(name: "PI 1", startDate: now)
        XCTAssertEqual(program.endDate, TestSupport.day(90, from: now), "The end date is exclusive: day 90 is the first day after the PI.")
        XCTAssertEqual(SprintService.sprintEnd(from: now), TestSupport.day(14, from: now))
    }

    // MARK: - Starting sprints

    func testStartingASprintCreatesAnActiveTwoWeekSprintInsideAProgramIncrement() throws {
        let (context, project) = try makeFixture()
        let sprint = SprintService.startTwoWeekSprint(in: project, context: context, now: now)
        XCTAssertEqual(sprint.state, .active)
        XCTAssertEqual(sprint.name, "Sprint 1")
        XCTAssertEqual(sprint.endDate, TestSupport.day(14, from: Calendar.current.startOfDay(for: now)), "A sprint starts at the start of its first day.")
        XCTAssertNotNil(sprint.program)
        XCTAssertEqual(SprintService.activeSprint(in: project)?.id, sprint.id)
    }

    func testSecondSprintStartsInTheSameProgramIncrementWhileRoomRemains() throws {
        let (context, project) = try makeFixture()
        let first = SprintService.startTwoWeekSprint(in: project, context: context, now: now)
        let second = SprintService.startTwoWeekSprint(in: project, context: context, now: TestSupport.day(14, from: now))
        XCTAssertEqual(first.program?.id, second.program?.id)
        XCTAssertEqual(second.name, "Sprint 2")
    }

    func testSprintThatWouldRunPastTheProgramIncrementStartsANewOne() throws {
        let (context, project) = try makeFixture()
        let first = SprintService.startTwoWeekSprint(in: project, context: context, now: now)
        let late = SprintService.startTwoWeekSprint(in: project, context: context, now: TestSupport.day(80, from: now))
        XCTAssertNotEqual(first.program?.id, late.program?.id)
        XCTAssertEqual(project.programIncrements.count, 2)
    }

    func testCurrentProgramIsTheOneCoveringToday() throws {
        let (context, project) = try makeFixture()
        let first = ProgramIncrement(name: "PI 1", startDate: now)
        let second = ProgramIncrement(name: "PI 2", startDate: TestSupport.day(90, from: now))
        project.programIncrements = [first, second]
        XCTAssertEqual(SprintService.currentProgram(in: project, now: TestSupport.day(10, from: now))?.id, first.id)
        XCTAssertEqual(SprintService.currentProgram(in: project, now: TestSupport.day(120, from: now))?.id, second.id)
    }

    // MARK: - Closing sprints and rollover

    func testClosingASprintRollsUnfinishedWorkIntoTheNextSprintAndKeepsDoneWorkBehind() throws {
        let (context, project) = try makeFixture()
        let sprint = SprintService.startTwoWeekSprint(in: project, context: context, now: now)
        let open = WorkItemService.createItem(in: project, type: .task, summary: "Open", context: context)
        let finished = WorkItemService.createItem(in: project, type: .task, summary: "Finished", context: context)
        XCTAssertTrue(WorkItemService.setCloseStatement("Shipped", of: finished, context: context))
        XCTAssertTrue(WorkItemService.changeStatus(of: finished, to: .done, context: context))
        SprintService.assign(open, to: sprint, context: context)
        SprintService.assign(finished, to: sprint, context: context)

        SprintService.complete(sprint, context: context, now: now)

        XCTAssertEqual(sprint.state, .closed)
        let next = try XCTUnwrap(project.sprints.first { $0.state == .future })
        XCTAssertEqual(next.startDate, TestSupport.day(1, from: Calendar.current.startOfDay(for: now)), "The next sprint starts the day after closing; closing day is grooming.")
        XCTAssertEqual(open.sprint?.id, next.id)
        XCTAssertEqual(finished.sprint?.id, sprint.id, "Done work stays with the closed sprint.")
        XCTAssertTrue(finished.archived, "Done work is archived when its sprint closes.")
        XCTAssertFalse(open.archived, "Open work is never archived; it rolls over.")
    }

    func testClosingASprintWithNoRoomLeftInThePIMovesOpenWorkToTheBacklog() throws {
        let (context, project) = try makeFixture()
        let program = ProgramIncrement(name: "PI 1", startDate: TestSupport.day(-90, from: now))
        context.insert(program)
        program.project = project
        let sprint = Sprint(name: "Last", startDate: TestSupport.day(-14, from: now), lengthDays: 14)
        context.insert(sprint)
        sprint.project = project
        sprint.program = program
        let open = WorkItemService.createItem(in: project, type: .task, summary: "Carry", context: context)
        SprintService.assign(open, to: sprint, context: context)

        SprintService.complete(sprint, context: context, now: now)

        XCTAssertNil(open.sprint, "Without room in the PI, open work goes to the Backlog.")
        XCTAssertEqual(project.sprints.filter { $0.state == .future }.count, 0)
    }

    func testCompletingAnAlreadyClosedSprintChangesNothing() throws {
        let (context, project) = try makeFixture()
        let sprint = SprintService.startTwoWeekSprint(in: project, context: context, now: now)
        SprintService.complete(sprint, context: context, now: now)
        let sprintCount = project.sprints.count
        SprintService.complete(sprint, context: context, now: now)
        XCTAssertEqual(project.sprints.count, sprintCount)
    }

    func testAdvanceClosesEveryOverdueActiveSprint() throws {
        let (context, project) = try makeFixture()
        let old = SprintService.startTwoWeekSprint(in: project, context: context, now: TestSupport.day(-30, from: now))
        let current = SprintService.startTwoWeekSprint(in: project, context: context, now: now)
        SprintService.advance(project, context: context, now: now)
        XCTAssertEqual(old.state, .closed)
        XCTAssertEqual(current.state, .active, "A sprint that has not ended stays open.")
    }

    func testProgressCountsDoneItemsInASprint() throws {
        let (context, project) = try makeFixture()
        let sprint = SprintService.startTwoWeekSprint(in: project, context: context, now: now)
        let a = WorkItemService.createItem(in: project, type: .task, summary: "A", context: context)
        let b = WorkItemService.createItem(in: project, type: .task, summary: "B", context: context)
        SprintService.assign(a, to: sprint, context: context)
        SprintService.assign(b, to: sprint, context: context)
        XCTAssertTrue(WorkItemService.setCloseStatement("Shipped", of: a, context: context))
        XCTAssertTrue(WorkItemService.changeStatus(of: a, to: .done, context: context))
        let progress = SprintService.progress(of: sprint)
        XCTAssertEqual(progress.done, 1)
        XCTAssertEqual(progress.total, 2)
    }

    func testAssigningToTheSameSprintRecordsNothing() throws {
        let (context, project) = try makeFixture()
        let sprint = SprintService.startTwoWeekSprint(in: project, context: context, now: now)
        let item = WorkItemService.createItem(in: project, type: .task, summary: "Once", context: context)
        SprintService.assign(item, to: sprint, context: context)
        let count = item.activityLogs.count
        SprintService.assign(item, to: sprint, context: context)
        XCTAssertEqual(item.activityLogs.count, count)
    }

    // MARK: - Dependencies

    func testBlockingLinkIsCreatedAndRecordedOnBothItems() throws {
        let (context, project) = try makeFixture()
        let blocker = WorkItemService.createItem(in: project, type: .task, summary: "Blocker", context: context)
        let blocked = WorkItemService.createItem(in: project, type: .task, summary: "Blocked", context: context)
        try DependencyService.addBlocking(blocker: blocker, blocked: blocked, context: context)
        XCTAssertEqual(blocker.outgoingLinks.count, 1)
        XCTAssertTrue(blocker.activityLogs.contains { $0.field == "Blocks" })
        XCTAssertTrue(blocked.activityLogs.contains { $0.field == "Blocked by" })
    }

    func testItemCannotBlockItself() throws {
        let (context, project) = try makeFixture()
        let item = WorkItemService.createItem(in: project, type: .task, summary: "Self", context: context)
        XCTAssertThrowsError(try DependencyService.addBlocking(blocker: item, blocked: item, context: context)) { error in
            XCTAssertEqual(error as? DependencyService.LinkError, .sameItem)
        }
    }

    func testDuplicateBlockingLinkIsRefused() throws {
        let (context, project) = try makeFixture()
        let a = WorkItemService.createItem(in: project, type: .task, summary: "A", context: context)
        let b = WorkItemService.createItem(in: project, type: .task, summary: "B", context: context)
        try DependencyService.addBlocking(blocker: a, blocked: b, context: context)
        XCTAssertThrowsError(try DependencyService.addBlocking(blocker: a, blocked: b, context: context)) { error in
            XCTAssertEqual(error as? DependencyService.LinkError, .duplicate)
        }
    }

    func testLinkThatWouldCloseALoopIsRefusedThroughIndirectChain() throws {
        let (context, project) = try makeFixture()
        let a = WorkItemService.createItem(in: project, type: .task, summary: "A", context: context)
        let b = WorkItemService.createItem(in: project, type: .task, summary: "B", context: context)
        let c = WorkItemService.createItem(in: project, type: .task, summary: "C", context: context)
        try DependencyService.addBlocking(blocker: a, blocked: b, context: context)
        try DependencyService.addBlocking(blocker: b, blocked: c, context: context)
        XCTAssertThrowsError(try DependencyService.addBlocking(blocker: c, blocked: a, context: context)) { error in
            XCTAssertEqual(error as? DependencyService.LinkError, .cycle)
        }
    }

    func testRemovingALinkDeletesIt() throws {
        let (context, project) = try makeFixture()
        let a = WorkItemService.createItem(in: project, type: .task, summary: "A", context: context)
        let b = WorkItemService.createItem(in: project, type: .task, summary: "B", context: context)
        try DependencyService.addBlocking(blocker: a, blocked: b, context: context)
        let link = try XCTUnwrap(a.outgoingLinks.first)
        DependencyService.remove(link, context: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<WorkItemLink>()).count, 0)
    }

    func testReachesFollowsBlockingChainsOnlyForward() throws {
        let (context, project) = try makeFixture()
        let a = WorkItemService.createItem(in: project, type: .task, summary: "A", context: context)
        let b = WorkItemService.createItem(in: project, type: .task, summary: "B", context: context)
        try DependencyService.addBlocking(blocker: a, blocked: b, context: context)
        XCTAssertTrue(DependencyService.reaches(from: a, to: b))
        XCTAssertFalse(DependencyService.reaches(from: b, to: a))
    }
}
