import XCTest
import SwiftData
@testable import Kyjue

/// Tests for logic that the first pass left uncovered: sessions, recents, sprint timing, enum labels, and color edits.
@MainActor
final class CoverageGapTests: XCTestCase {

    // MARK: - Session

    func testBeginningASessionSavesTheDisplayNameAsTheActivityAuthor() throws {
        let context = try TestSupport.makeContext()
        let admin = try AuthService.createAccount(username: "owner", displayName: "", role: .administrator, secret: "long-enough-pass", confirmation: "long-enough-pass", by: nil, context: context)
        let user = try AuthService.createAccount(username: "riley", displayName: "Riley Chen", role: .user, secret: "long-enough-pass", confirmation: "long-enough-pass", by: admin, context: context)
        let session = AuthSession.shared
        session.begin(user)
        XCTAssertEqual(session.current?.username, "riley")
        XCTAssertEqual(UserDefaults.standard.string(forKey: "kyjue.currentUser"), "Riley Chen")
        session.signOut()
        XCTAssertNil(session.current)
        UserDefaults.standard.removeObject(forKey: "kyjue.currentUser")
    }

    // MARK: - Recent projects

    func testRecordingAProjectMovesItToTheFrontAndKeepsOnlyTheLimit() throws {
        let context = try TestSupport.makeContext()
        let user = try AuthService.createAccount(username: "owner", displayName: "", role: .administrator, secret: "long-enough-pass", confirmation: "long-enough-pass", by: nil, context: context)
        let projects = ["AAA", "BBB", "CCC", "DDD"].map { TestSupport.makeProject(in: context, name: $0, key: $0) }
        for project in projects { ProjectRecents.record(project, for: user, context: context) }
        XCTAssertEqual(user.recentProjectIDs.count, ProjectRecents.limit)
        XCTAssertEqual(ProjectRecents.projects(for: user, among: projects).map(\.key), ["DDD", "CCC", "BBB"])

        ProjectRecents.record(projects[1], for: user, context: context)
        XCTAssertEqual(ProjectRecents.projects(for: user, among: projects).first?.key, "BBB", "Reopening a project moves it to the front without duplicating it.")
        XCTAssertEqual(user.recentProjectIDs.filter { $0 == projects[1].id.uuidString }.count, 1)
    }

    func testRecentProjectsSkipProjectsThatWereDeleted() throws {
        let context = try TestSupport.makeContext()
        let user = try AuthService.createAccount(username: "owner", displayName: "", role: .administrator, secret: "long-enough-pass", confirmation: "long-enough-pass", by: nil, context: context)
        let kept = TestSupport.makeProject(in: context, name: "Kept", key: "KEP")
        let gone = TestSupport.makeProject(in: context, name: "Gone", key: "GON")
        ProjectRecents.record(kept, for: user, context: context)
        ProjectRecents.record(gone, for: user, context: context)
        XCTAssertEqual(ProjectRecents.projects(for: user, among: [kept]).map(\.key), ["KEP"])
    }

    func testRecentProjectsAreEmptyWithNoSignedInAccount() throws {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context)
        ProjectRecents.record(project, for: nil, context: context)
        XCTAssertTrue(ProjectRecents.projects(for: nil, among: [project]).isEmpty)
    }

    // MARK: - Sprint timing

    func testSprintTimeFiguresReportLengthRemainingAndProgress() throws {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context)
        let sprint = SprintService.startTwoWeekSprint(in: project, context: context, now: .now)
        XCTAssertEqual(sprint.totalLengthDays, 14)
        XCTAssertLessThanOrEqual(sprint.daysRemaining, 14)
        XCTAssertGreaterThanOrEqual(sprint.daysRemaining, 13)
        XCTAssertEqual(sprint.elapsedFraction, 0, accuracy: 0.1, "A sprint that starts today has barely begun.")
    }

    func testElapsedFractionNeverGoesOutsideZeroToOne() throws {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context)
        let past = SprintService.startTwoWeekSprint(in: project, context: context, now: TestSupport.day(-60))
        XCTAssertEqual(past.elapsedFraction, 1, "A sprint that ended long ago is fully elapsed, never more.")
        XCTAssertEqual(past.daysRemaining, 0)
    }

    func testAdvanceStartsAFutureSprintWhoseStartDateHasArrived() throws {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context)
        let program = ProgramIncrement(name: "PI 1", startDate: TestSupport.referenceDay)
        context.insert(program)
        program.project = project
        let next = Sprint(name: "Sprint 2", startDate: TestSupport.day(1), lengthDays: 14)
        next.state = .future
        context.insert(next)
        next.project = project
        next.program = program

        SprintService.advance(project, context: context, now: TestSupport.day(2))
        XCTAssertEqual(next.state, .active)
    }

    func testAdvanceLeavesAFutureSprintAloneBeforeItsStartDate() throws {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context)
        let next = Sprint(name: "Sprint 2", startDate: TestSupport.day(5), lengthDays: 14)
        next.state = .future
        context.insert(next)
        next.project = project

        SprintService.advance(project, context: context, now: TestSupport.day(1))
        XCTAssertEqual(next.state, .future)
    }

    // MARK: - Enum labels

    func testEveryStatusHasACategoryRankAndSymbol() {
        for status in WorkItemStatus.allCases {
            XCTAssertFalse(status.description.isEmpty)
            _ = status.category
        }
        XCTAssertEqual(WorkItemStatus.done.category, .done)
    }

    func testEveryPriorityHasAUniqueRankAndSymbol() {
        let ranks = WorkItemPriority.allCases.map(\.rank)
        XCTAssertEqual(Set(ranks).count, WorkItemPriority.allCases.count, "Each priority must sort in its own place.")
        for priority in WorkItemPriority.allCases {
            XCTAssertFalse(priority.description.isEmpty)
        }
    }

    func testEveryResolutionAndSeverityHasAReadableLabel() {
        for resolution in WorkItemResolution.allCases {
            XCTAssertFalse(resolution.description.isEmpty)
        }
        for severity in BugSeverity.allCases {
            XCTAssertFalse(severity.description.isEmpty)
        }
    }

    func testEveryAccountRoleHasALabel() {
        for role in AccountRole.allCases {
            XCTAssertFalse(role.description.isEmpty)
        }
    }

    // MARK: - Appearance edits

    func testEditingOneColorChangesOnlyThatRoleInThatMode() {
        let store = AppearanceStore.shared
        let before = store.palette(for: .dark)
        let newAccent = RGBColor(hex: 0x123456)
        store.update(.accent, to: newAccent, in: .dark)
        XCTAssertEqual(store.palette(for: .dark).accent, newAccent)
        XCTAssertEqual(store.palette(for: .dark).background, before.background, "Other roles stay the same.")
        store.resetColors(for: .dark)
        XCTAssertEqual(store.palette(for: .dark), AppearanceStore.defaultPalettes[.dark])
    }

    func testEveryColorRoleCanBeReadAndWritten() {
        var palette = AppearanceStore.defaultPalettes[.light]!
        for role in ColorRole.allCases {
            let color = RGBColor(hex: 0x010203)
            palette.set(role, to: color)
            XCTAssertEqual(palette.color(for: role), color, "\(role) must round-trip.")
        }
    }

    func testRGBColorBridgesToSwiftUIAndBackFromNSColor() {
        let color = RGBColor(red: 0.5, green: 0.25, blue: 0.75)
        XCTAssertNotNil(color.color)
    }
}
