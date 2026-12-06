import XCTest
import SwiftData
@testable import Kyjue

@MainActor
final class BackupServiceTests: XCTestCase {
    private var folder: URL!
    private var defaults: UserDefaults!
    /// Test-only password, the same literal the other tests use. Never a real credential.
    private static let testPassword = "long-enough-pass"

    override func setUpWithError() throws {
        folder = try TestSupport.makeTemporaryFolder()
        AdminService.rootOverride = folder
        defaults = TestSupport.makeDefaults()
        // XCTest runs setUp on the main thread, so the main-actor sign-in is safe here.
        try MainActor.assumeIsolated { try Self.signInTestAdministrator() }
    }

    override func tearDownWithError() throws {
        MainActor.assumeIsolated { AuthSession.shared.signOut() }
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

    // MARK: - Round trip

    func testBackupRoundTripRestoresItemsCommentsLinksAndSprintMembership() throws {
        let source = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: source)
        let blocker = WorkItemService.createItem(in: project, type: .task, summary: "Write schema", context: source)
        let blocked = WorkItemService.createItem(in: project, type: .task, summary: "Ship migration", context: source)
        WorkItemService.addComment("Reviewed", to: blocker, context: source)
        try DependencyService.addBlocking(blocker: blocker, blocked: blocked, context: source)
        let sprint = SprintService.startTwoWeekSprint(in: project, context: source, now: TestSupport.referenceDay)
        SprintService.assign(blocker, to: sprint, context: source)
        try source.save()

        defaults.set("wide", forKey: KyjueSettingsKey.boardWidthStyle)
        let url = try BackupService.makeBackup(context: source, selected: nil, options: BackupOptions(), defaults: defaults, now: TestSupport.referenceDay)

        let target = try TestSupport.makeContext()
        let report = try BackupService.restore(
            from: url, options: RestoreOptions(), context: target,
            defaults: TestSupport.makeDefaults(), reloadAppearance: false
        )

        XCTAssertEqual(report.projects, ["Alpha"])
        let restored = try target.fetch(FetchDescriptor<Project>())
        XCTAssertEqual(restored.count, 1)
        let items = restored[0].items.sorted { $0.numericId < $1.numericId }
        XCTAssertEqual(items.map(\.summary), ["Write schema", "Ship migration"])
        XCTAssertEqual(items[0].comments.map(\.body), ["Reviewed"])
        XCTAssertEqual(items[0].outgoingLinks.first?.target?.itemKey, items[1].itemKey)
        XCTAssertEqual(items[0].sprint?.name, sprint.name)
        XCTAssertNil(items[1].sprint)
    }

    func testBackupRestoresProjectNumberingSoNewItemsDoNotReuseKeys() throws {
        let source = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: source)
        _ = WorkItemService.createItem(in: project, type: .task, summary: "One", context: source)
        _ = WorkItemService.createItem(in: project, type: .task, summary: "Two", context: source)
        let url = try BackupService.makeBackup(context: source, selected: nil, options: BackupOptions(), defaults: defaults)

        let target = try TestSupport.makeContext()
        _ = try BackupService.restore(from: url, options: RestoreOptions(), context: target, defaults: TestSupport.makeDefaults(), reloadAppearance: false)
        let restored = try XCTUnwrap(target.fetch(FetchDescriptor<Project>()).first)
        let restoredKeys = Set(restored.items.map(\.itemKey))
        let next = WorkItemService.createItem(in: restored, type: .task, summary: "Three", context: target)
        XCTAssertEqual(next.numericId, 3, "The restored counter continues after the highest restored number.")
        XCTAssertEqual(next.itemKey.count, Project.itemKeyLength, "New keys are four characters.")
        XCTAssertFalse(restoredKeys.contains(next.itemKey), "A new item never reuses a key from the restored items.")
    }

    // MARK: - Restore modes

    func testRestoreKeepsOriginalNameWhenKeyIsFree() throws {
        let url = try writeSingleProjectBackup(name: "Alpha", key: "ALP")
        let target = try TestSupport.makeContext()
        let report = try BackupService.restore(from: url, options: RestoreOptions(), context: target, defaults: TestSupport.makeDefaults(), reloadAppearance: false)
        XCTAssertEqual(report.projects, ["Alpha"])
        XCTAssertTrue(report.copies.isEmpty)
    }

    func testRestoreAddsRestoredCopyWhenKeyAlreadyExists() throws {
        let url = try writeSingleProjectBackup(name: "Alpha", key: "ALP")
        let target = try TestSupport.makeContext()
        _ = TestSupport.makeProject(in: target, name: "Existing", key: "ALP")
        let report = try BackupService.restore(from: url, options: RestoreOptions(), context: target, defaults: TestSupport.makeDefaults(), reloadAppearance: false)
        XCTAssertEqual(report.projects, ["Alpha (restored)"])
        XCTAssertEqual(report.copies, ["Alpha (restored)"])
        XCTAssertEqual(try target.fetch(FetchDescriptor<Project>()).count, 2, "The existing project must not be changed or removed.")
    }

    func testRestoreAsCopiesAlwaysAddsRestoredNameEvenWhenKeyIsFree() throws {
        let url = try writeSingleProjectBackup(name: "Alpha", key: "ALP")
        let target = try TestSupport.makeContext()
        let report = try BackupService.restore(from: url, options: RestoreOptions(keepOriginalNames: false), context: target, defaults: TestSupport.makeDefaults(), reloadAppearance: false)
        XCTAssertEqual(report.projects, ["Alpha (restored)"])
    }

    // MARK: - Settings

    func testRestoreWritesSavedSettingsAndRemapsSelectedProjectToNewID() throws {
        let source = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: source)
        try source.save()
        defaults.set("wide", forKey: KyjueSettingsKey.boardWidthStyle)
        defaults.set("status", forKey: KyjueSettingsKey.swimlaneGrouping)
        defaults.set(project.id.uuidString, forKey: KyjueSettingsKey.selectedProjectID)
        let url = try BackupService.makeBackup(context: source, selected: nil, options: BackupOptions(), defaults: defaults)

        let target = try TestSupport.makeContext()
        let restoredDefaults = TestSupport.makeDefaults()
        let report = try BackupService.restore(from: url, options: RestoreOptions(), context: target, defaults: restoredDefaults, reloadAppearance: false)
        let restoredProject = try XCTUnwrap(target.fetch(FetchDescriptor<Project>()).first)

        XCTAssertTrue(report.settingsRestored)
        XCTAssertEqual(restoredDefaults.string(forKey: KyjueSettingsKey.boardWidthStyle), "wide")
        XCTAssertEqual(restoredDefaults.string(forKey: KyjueSettingsKey.swimlaneGrouping), "status")
        XCTAssertEqual(restoredDefaults.string(forKey: KyjueSettingsKey.selectedProjectID), restoredProject.id.uuidString)
    }

    func testRestoreLeavesSettingsAloneWhenOptionIsOff() throws {
        let source = try TestSupport.makeContext()
        _ = TestSupport.makeProject(in: source)
        try source.save()
        defaults.set("wide", forKey: KyjueSettingsKey.boardWidthStyle)
        let url = try BackupService.makeBackup(context: source, selected: nil, options: BackupOptions(), defaults: defaults)

        let untouched = TestSupport.makeDefaults()
        untouched.set("compact", forKey: KyjueSettingsKey.boardWidthStyle)
        let report = try BackupService.restore(from: url, options: RestoreOptions(restoreSettings: false), context: try TestSupport.makeContext(), defaults: untouched, reloadAppearance: false)
        XCTAssertFalse(report.settingsRestored)
        XCTAssertEqual(untouched.string(forKey: KyjueSettingsKey.boardWidthStyle), "compact")
    }

    func testBackupWithSettingsOffOmitsSettingsBlock() throws {
        let source = try TestSupport.makeContext()
        _ = TestSupport.makeProject(in: source)
        try source.save()
        let url = try BackupService.makeBackup(context: source, selected: nil, options: BackupOptions(includeSettings: false), defaults: defaults)
        let document = try decodeDocument(at: url)
        XCTAssertNil(document.settings)
    }

    // MARK: - Contents and safety

    func testBackupFileNeverContainsPasswordHashSaltOrAgentToken() throws {
        let source = try TestSupport.makeContext()
        let admin = try AuthService.createAccount(username: "owner", displayName: "Owner", role: .administrator, secret: "long-enough-pass", confirmation: "long-enough-pass", by: nil, context: source)
        XCTAssertFalse(admin.passwordHash.isEmpty)
        let url = try BackupService.makeBackup(context: source, selected: nil, options: BackupOptions(), defaults: defaults)
        let text = try String(contentsOf: url, encoding: .utf8)
        for forbidden in ["passwordHash", "salt", "iterations", "agentToken"] {
            XCTAssertFalse(text.contains("\"\(forbidden)\""), "Backup must never contain \(forbidden).")
        }
        XCTAssertTrue(text.contains("\"owner\""), "The account name itself is listed.")
    }

    func testRestoreReportsAccountsThatNeedToBeCreatedAgain() throws {
        let source = try TestSupport.makeContext()
        _ = try AuthService.createAccount(username: "owner", displayName: "Owner", role: .administrator, secret: "long-enough-pass", confirmation: "long-enough-pass", by: nil, context: source)
        let url = try BackupService.makeBackup(context: source, selected: nil, options: BackupOptions(), defaults: defaults)
        let report = try BackupService.restore(from: url, options: RestoreOptions(), context: try TestSupport.makeContext(), defaults: TestSupport.makeDefaults(), reloadAppearance: false)
        XCTAssertEqual(report.accountsNotRestored, ["owner"])
        XCTAssertTrue(report.summary.contains("Create them again"))
    }

    func testBackupOptionsCanLeaveOutCommentsAndHistory() throws {
        let source = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: source)
        let item = WorkItemService.createItem(in: project, type: .task, summary: "Noisy", context: source)
        WorkItemService.addComment("A comment", to: item, context: source)
        let url = try BackupService.makeBackup(context: source, selected: nil, options: BackupOptions(includeComments: false, includeHistory: false), defaults: defaults)
        let backedUp = try decodeDocument(at: url).projects[0].items[0]
        XCTAssertTrue(backedUp.comments.isEmpty)
        XCTAssertTrue(backedUp.activity.isEmpty)
    }

    func testSelectedProjectScopeBacksUpOnlyThatProject() throws {
        let source = try TestSupport.makeContext()
        let alpha = TestSupport.makeProject(in: source, name: "Alpha", key: "ALP")
        _ = TestSupport.makeProject(in: source, name: "Beta", key: "BET")
        let url = try BackupService.makeBackup(context: source, selected: alpha, options: BackupOptions(scope: .selectedProject), defaults: defaults)
        XCTAssertEqual(try decodeDocument(at: url).projects.map(\.name), ["Alpha"])
    }

    // MARK: - Format compatibility

    func testVersionOneBackupWithoutSettingsStillRestores() throws {
        let json = """
        {"format":"kyjue-backup","version":1,"createdAt":"2026-03-02T09:00:00Z",
         "projects":[{"id":"\(UUID().uuidString)","name":"Old","key":"OLD","category":"Software","lead":"","description":"",
           "createdAt":"2026-03-01T00:00:00Z","requiresChangeRequestApproval":false,"sprints":[],"programIncrements":[],
           "items":[{"id":"\(UUID().uuidString)","itemKey":"OLD-1","numericId":1,"type":"task","summary":"Legacy","details":"",
             "status":"todo","priority":"medium","resolution":"none","labels":[],"assignee":"","reporter":"","creator":"",
             "createdAt":"2026-03-01T00:00:00Z","updatedAt":"2026-03-01T00:00:00Z","dueDate":null,"targetStart":null,"targetEnd":null,
             "parentKey":null,"sprintName":null,"typeFields":{},"comments":[],"activity":[]}]}],
         "users":[]}
        """
        let url = folder.appending(path: "kyjue-backup-v1.json")
        try json.write(to: url, atomically: true, encoding: .utf8)
        let target = try TestSupport.makeContext()
        let report = try BackupService.restore(from: url, options: RestoreOptions(), context: target, defaults: TestSupport.makeDefaults(), reloadAppearance: false)
        XCTAssertEqual(report.projects, ["Old"])
        XCTAssertFalse(report.settingsRestored)
        let project = try XCTUnwrap(target.fetch(FetchDescriptor<Project>()).first)
        XCTAssertEqual(project.items.first?.summary, "Legacy")
    }

    func testRestoreRejectsFileThatIsNotAKyjueBackup() throws {
        let url = folder.appending(path: "other.json")
        try #"{"format":"something-else","version":2,"createdAt":"2026-03-02T09:00:00Z","projects":[],"users":[]}"#.write(to: url, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try BackupService.restore(from: url, options: RestoreOptions(), context: try TestSupport.makeContext(), defaults: TestSupport.makeDefaults(), reloadAppearance: false)) { error in
            XCTAssertEqual(error as? AdminError, .unsupportedBackup)
        }
    }

    func testRestoreRejectsBackupFromANewerVersion() throws {
        let url = folder.appending(path: "future.json")
        try #"{"format":"kyjue-backup","version":99,"createdAt":"2026-03-02T09:00:00Z","projects":[],"users":[]}"#.write(to: url, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try BackupService.restore(from: url, options: RestoreOptions(), context: try TestSupport.makeContext(), defaults: TestSupport.makeDefaults(), reloadAppearance: false))
    }

    // MARK: - Retention

    func testPruneKeepsOnlyTheNewestBackups() throws {
        let source = try TestSupport.makeContext()
        _ = TestSupport.makeProject(in: source)
        for offset in 0..<4 {
            _ = try BackupService.makeBackup(context: source, selected: nil, options: BackupOptions(keepLatest: 10), defaults: defaults, now: TestSupport.day(offset))
        }
        try BackupService.pruneBackups(keep: 2)
        XCTAssertEqual(BackupService.backupFiles().count, 2)
    }

    func testPruneNeverDeletesFilesThatAreNotKyjueBackups() throws {
        let stray = folder.appending(path: "backups/notes.txt")
        try FileManager.default.createDirectory(at: stray.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "keep me".write(to: stray, atomically: true, encoding: .utf8)
        try BackupService.pruneBackups(keep: 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: stray.path))
    }

    // MARK: - Helpers

    private func writeSingleProjectBackup(name: String, key: String) throws -> URL {
        let source = try TestSupport.makeContext()
        _ = TestSupport.makeProject(in: source, name: name, key: key)
        try source.save()
        return try BackupService.makeBackup(context: source, selected: nil, options: BackupOptions(), defaults: defaults)
    }

    private func decodeDocument(at url: URL) throws -> BackupDocument {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(BackupDocument.self, from: Data(contentsOf: url))
    }
}
