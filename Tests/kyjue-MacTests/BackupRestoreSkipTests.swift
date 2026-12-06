import XCTest
import SwiftData
@testable import Kyjue

/// Restore rule: an expired archived item is skipped on restore and reported in the summary.
/// Written against the rule before the restore change lands in BackupService.swift (owner decision, 2026-12-06).
@MainActor
final class BackupRestoreSkipTests: XCTestCase {
    private var folder: URL!
    private var defaults: UserDefaults!
    /// Test-only password, the same literal the other tests use. Never a real credential.
    private static let testPassword = "long-enough-pass"

    override func setUpWithError() throws {
        folder = try TestSupport.makeTemporaryFolder()
        AdminService.rootOverride = folder
        defaults = TestSupport.makeDefaults()
        // XCTest runs setUp on the main thread, so the main-actor sign-in is safe here.
        try Self.signInTestAdministrator()
    }

    override func tearDownWithError() throws {
        AuthSession.shared.signOut()
        UserDefaults.standard.removeObject(forKey: "kyjue.currentUser")
        AdminService.rootOverride = nil
        try? FileManager.default.removeItem(at: folder)
    }

    /// BackupService requires a signed-in administrator, so sign one in through AuthService.
    @MainActor
    private static func signInTestAdministrator() throws {
        let context = try TestSupport.makeContext()
        let admin = try AuthService.createAccount(username: "owner", displayName: "Owner", role: .administrator, secret: testPassword, confirmation: testPassword, by: nil, context: context)
        AuthSession.shared.begin(admin)
    }

    /// Literal calendar date at noon local time, so the expected values do not come from the code under test.
    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var parts = DateComponents()
        parts.year = year
        parts.month = month
        parts.day = day
        parts.hour = 12
        return Calendar.current.date(from: parts)!
    }

    func testExpiredArchivedItemIsSkippedOnRestoreAndReportedInTheSummary() throws {
        let source = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: source)

        // Sprint closed 1 Jan 2025: 90 days later was long before today, so its archived item has expired.
        let expiredSprint = Sprint(name: "Sprint 1", startDate: date(2025, 1, 1))
        expiredSprint.endDate = date(2025, 1, 14)
        expiredSprint.closedAt = date(2025, 1, 1)
        expiredSprint.state = .closed
        expiredSprint.project = project
        source.insert(expiredSprint)
        let expired = WorkItemService.createItem(in: project, type: .task, summary: "Expired archived work", context: source)
        expired.archived = true
        expired.sprint = expiredSprint

        // Control: an archived item with no sprint never expires, so it must still be restored.
        let control = WorkItemService.createItem(in: project, type: .task, summary: "Never-expiring archived work", context: source)
        control.archived = true
        try source.save()

        let url = try BackupService.makeBackup(context: source, selected: nil, options: BackupOptions(), defaults: defaults, now: TestSupport.referenceDay)

        let target = try TestSupport.makeContext()
        let report = try BackupService.restore(
            from: url, options: RestoreOptions(), context: target,
            defaults: TestSupport.makeDefaults(), reloadAppearance: false
        )

        let restored = try target.fetch(FetchDescriptor<Project>())
        let summaries = restored.first?.items.map(\.summary) ?? []
        XCTAssertFalse(summaries.contains("Expired archived work"), "An expired archived item must not come back on restore.")
        XCTAssertTrue(summaries.contains("Never-expiring archived work"), "A non-expired archived item must still be restored.")
        XCTAssertTrue(report.summary.localizedCaseInsensitiveContains("expired"), "The restore summary must report the skipped expired item.")
    }
}
