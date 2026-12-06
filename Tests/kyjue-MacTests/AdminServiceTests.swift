import XCTest
import SwiftData
@testable import Kyjue

@MainActor
final class AdminServiceTests: XCTestCase {
    private var folder: URL!
    /// Test-only password, the same literal the other tests use. Never a real credential.
    private static let testPassword = "long-enough-pass"

    override func setUpWithError() throws {
        folder = try TestSupport.makeTemporaryFolder()
        AdminService.rootOverride = folder
        // XCTest runs setUp on the main thread, so the main-actor sign-in is safe here.
        try MainActor.assumeIsolated { try Self.signInTestAdministrator() }
    }

    override func tearDownWithError() throws {
        MainActor.assumeIsolated { AuthSession.shared.signOut() }
        UserDefaults.standard.removeObject(forKey: "kyjue.currentUser")
        AdminService.rootOverride = nil
        try? FileManager.default.removeItem(at: folder)
    }

    /// AdminService requires a signed-in administrator, so sign one in through AuthService.
    @MainActor
    private static func signInTestAdministrator() throws {
        let context = try TestSupport.makeContext()
        let admin = try AuthService.createAccount(username: "owner", displayName: "Owner", role: .administrator, secret: testPassword, confirmation: testPassword, by: nil, context: context)
        AuthSession.shared.begin(admin)
    }

    // MARK: - CSV escaping (RFC 4180)

    func testCSVFieldLeavesPlainTextUnquoted() {
        XCTAssertEqual(AdminService.csvField("Plain text"), "Plain text")
        XCTAssertEqual(AdminService.csvField(""), "")
    }

    func testCSVFieldQuotesValuesWithCommasNewlinesAndQuotes() {
        let cases: [(input: String, expected: String)] = [
            ("a,b", "\"a,b\""),
            ("line one\nline two", "\"line one\nline two\""),
            ("carriage\rreturn", "\"carriage\rreturn\""),
            ("say \"hi\"", "\"say \"\"hi\"\"\""),
            ("\"", "\"\"\"\""),
            ("a,\"b\"\nc", "\"a,\"\"b\"\"\nc\"")
        ]
        for testCase in cases {
            XCTAssertEqual(AdminService.csvField(testCase.input), testCase.expected, "Input: \(testCase.input.debugDescription)")
        }
    }

    // MARK: - Dumps and logs

    func testItemsCSVDumpHasHeaderAndOneRowPerItemWithEscapedSummary() throws {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context)
        _ = WorkItemService.createItem(in: project, type: .task, summary: "Fix login, then test", context: context)
        _ = WorkItemService.createItem(in: project, type: .bug, summary: "Quote \"trouble\"", context: context)

        let url = try AdminService.dumpItemsCSV(project, now: TestSupport.referenceDay)
        let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: true)
        XCTAssertEqual(lines.count, 3, "One header line plus two items.")
        XCTAssertTrue(lines[0].hasPrefix("Key,Type,Summary,"))
        XCTAssertTrue(lines[1].contains("\"Fix login, then test\""))
        XCTAssertTrue(lines[2].contains("\"Quote \"\"trouble\"\"\""))
    }

    func testActivityLogExportReplacesTabsAndNewlinesInValues() throws {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context)
        let item = WorkItemService.createItem(in: project, type: .task, summary: "Tabbed", context: context)
        WorkItemService.record(field: "Note", from: "a\tb", to: "c\nd", on: item, context: context)

        let url = try AdminService.exportActivityLog(project, now: TestSupport.referenceDay)
        let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
        XCTAssertEqual(lines[0], "timestamp\tauthor\titem\tfield\told\tnew")
        for line in lines.dropFirst() {
            XCTAssertEqual(line.split(separator: "\t", omittingEmptySubsequences: false).count, 6, "Every row must have six columns.")
        }
    }

    func testStampIsFilenameSafeAndFixedWidth() {
        let stamp = AdminService.stamp(TestSupport.referenceDay)
        XCTAssertNotNil(stamp.range(of: #"^\d{4}-\d{2}-\d{2}-\d{6}$"#, options: .regularExpression))
    }

    // MARK: - Project changes

    func testRenameTrimsWhitespaceAndIgnoresEmptyName() throws {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context, name: "Old")
        try AdminService.rename(project, to: "   ")
        XCTAssertEqual(project.name, "Old")
        try AdminService.rename(project, to: "  New name  ")
        XCTAssertEqual(project.name, "New name")
    }

    func testSetDescriptionStoresTextAsGiven() throws {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context)
        try AdminService.setDescription(project, to: "Notes for the team")
        XCTAssertEqual(project.projectDescription, "Notes for the team")
    }

    func testDeleteRemovesProjectAndItsItems() throws {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context)
        _ = WorkItemService.createItem(in: project, type: .task, summary: "Doomed", context: context)
        try context.save()
        try AdminService.delete(project, context: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Project>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<WorkItem>()).count, 0)
    }

    // MARK: - Crash reports

    func testCrashIssueLinkOpensGitHubNewIssuePageWithTitleAndBody() throws {
        let url = try XCTUnwrap(AdminService.crashIssueURL(bundleName: "crash-2026-03-02-090000"))
        XCTAssertEqual(url.host(), "github.com")
        XCTAssertEqual(url.path(), "/rastawarlord/kyjue/issues/new")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertNotNil(items.first { $0.name == "title" }?.value)
        let body = try XCTUnwrap(items.first { $0.name == "body" }?.value)
        XCTAssertTrue(body.contains("crash-2026-03-02-090000"))
        XCTAssertTrue(body.contains("Paths in it are redacted"))
    }

    func testCrashIssueLinkWorksWithoutABundleName() throws {
        let url = try XCTUnwrap(AdminService.crashIssueURL(bundleName: nil))
        let body = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "body" }?.value ?? ""
        XCTAssertFalse(body.contains("( "), "No bundle name means no empty parentheses.")
    }

    func testFoldersAreCreatedUnderTheOverriddenRoot() throws {
        for folder in AdminService.Folder.allCases {
            let url = try AdminService.folderURL(folder)
            XCTAssertTrue(url.path().hasPrefix(self.folder.path()), "\(folder) must live under the test root.")
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path()))
        }
    }
}
