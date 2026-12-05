import Foundation
import SwiftData
import OSLog

/// Administrator tools: backups, CSV dumps, activity logs, and crash-report bundles.
/// Files are written under ~/Documents/kyjue-admin/. Password hashes and salts are never written out.
@MainActor
enum AdminService {
    private static let log = Logger(subsystem: "org.kyjue", category: "admin")

    enum Folder: String, CaseIterable {
        case backups, dumps, logs, crashReports = "crash-reports"
    }

    static var root: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Documents/kyjue-admin", directoryHint: .isDirectory)
    }

    static func folderURL(_ folder: Folder) throws -> URL {
        let url = root.appending(path: folder.rawValue, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Newest first, for the file lists in the admin panel.
    static func files(in folder: Folder) -> [URL] {
        guard let url = try? folderURL(folder),
              let entries = try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.contentModificationDateKey])
        else { return [] }
        return entries.sorted { modified($0) > modified($1) }
    }

    private static func modified(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    /// Filename-safe timestamp, for example 2026-12-05-013045.
    static func stamp(_ date: Date = .now) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(
            format: "%04d-%02d-%02d-%02d%02d%02d",
            parts.year ?? 0, parts.month ?? 0, parts.day ?? 0,
            parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0
        )
    }

    // MARK: - Project changes

    static func rename(_ project: Project, to name: String) {
        let value = name.trimmed
        guard !value.isEmpty else { return }
        project.name = value
    }

    static func setDescription(_ project: Project, to text: String) {
        project.projectDescription = text
    }

    /// Deletes the project and every work item, sprint, and program increment in it.
    static func delete(_ project: Project, context: ModelContext) throws {
        let name = project.name
        context.delete(project)
        try context.save()
        log.info("Project deleted: \(name, privacy: .public)")
    }

    // MARK: - Backup

    static func makeBackup(context: ModelContext, now: Date = .now) throws -> URL {
        let projects = try context.fetch(FetchDescriptor<Project>(sortBy: [SortDescriptor(\.name)]))
        let users = try context.fetch(FetchDescriptor<AppUser>(sortBy: [SortDescriptor(\.username)]))
        let document = BackupDocument(
            format: "kyjue-backup",
            version: 1,
            createdAt: now,
            projects: projects.map(ProjectBackup.init),
            users: users.map(UserBackup.init)
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let url = try folderURL(.backups).appending(path: "kyjue-backup-\(stamp(now)).json")
        try encoder.encode(document).write(to: url, options: .atomic)
        log.info("Backup written: \(url.lastPathComponent, privacy: .public)")
        return url
    }

    // MARK: - CSV dump

    static func dumpItemsCSV(_ project: Project, now: Date = .now) throws -> URL {
        let header = ["Key", "Type", "Summary", "Status", "Priority", "Resolution", "Assignee", "Reporter",
                      "Sprint", "Parent", "Labels", "Story Points", "Hours", "Severity", "Approver", "Approved By",
                      "Created", "Updated"]
        let iso = Date.ISO8601FormatStyle()
        var lines = [header.map(csvField).joined(separator: ",")]
        for item in project.items.sorted(by: { $0.numericId < $1.numericId }) {
            let row: [String] = [
                item.itemKey, item.type.description, item.summary, item.status.description,
                item.priority.description, item.resolution.description, item.assignee, item.reporter,
                item.sprint?.name ?? "", item.parent?.itemKey ?? "", item.labels.joined(separator: "; "),
                item.storyPoints.map { String($0) } ?? "", item.hoursEstimate.map { String($0) } ?? "",
                item.severity?.description ?? "", item.approver, item.approvedBy,
                item.createdAt.formatted(iso), item.updatedAt.formatted(iso)
            ]
            lines.append(row.map(csvField).joined(separator: ","))
        }
        let url = try folderURL(.dumps).appending(path: "\(project.key)-items-\(stamp(now)).csv")
        try (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Quotes a field when needed and doubles any inner quote marks (RFC 4180).
    static func csvField(_ value: String) -> String {
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    // MARK: - Activity log

    static func exportActivityLog(_ project: Project, now: Date = .now) throws -> URL {
        let iso = Date.ISO8601FormatStyle()
        var lines = ["timestamp\tauthor\titem\tfield\told\tnew"]
        let entries = project.items.flatMap { item in
            item.activityLogs.map { (item, $0) }
        }.sorted { $0.1.timestamp < $1.1.timestamp }
        for (item, entry) in entries {
            lines.append([
                entry.timestamp.formatted(iso), entry.author, item.itemKey,
                entry.field, entry.oldValue, entry.newValue
            ].map { $0.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ") }
                .joined(separator: "\t"))
        }
        let url = try folderURL(.logs).appending(path: "\(project.key)-activity-\(stamp(now)).tsv")
        try (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    // MARK: - Crash reports

    /// Crash files for this app in the system diagnostics folder, newest first.
    static func systemCrashReports() -> [URL] {
        let diagnostics = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Logs/DiagnosticReports", directoryHint: .isDirectory)
        guard let entries = try? FileManager.default.contentsOfDirectory(at: diagnostics, includingPropertiesForKeys: [.contentModificationDateKey]) else {
            return []
        }
        return entries
            .filter { $0.lastPathComponent.lowercased().hasPrefix("kyjue") }
            .sorted { modified($0) > modified($1) }
    }

    /// Copies crash files into a new bundle with the home folder path replaced by "~", plus a summary.
    /// Nothing is sent anywhere.
    static func makeCrashBundle(now: Date = .now) throws -> URL {
        let bundle = try folderURL(.crashReports).appending(path: "crash-\(stamp(now))", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let reports = systemCrashReports()
        var copied: [String] = []
        for report in reports {
            guard let text = try? String(contentsOf: report, encoding: .utf8) else { continue }
            let redacted = text.replacingOccurrences(of: home, with: "~")
            try redacted.write(to: bundle.appending(path: report.lastPathComponent), atomically: true, encoding: .utf8)
            copied.append(report.lastPathComponent)
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        var summary = """
        # Kyjue crash report bundle

        - Created: \(now.formatted(.iso8601))
        - App version: \(version) (build \(build))
        - macOS: \(os)
        - Crash files found: \(reports.count)
        - Crash files copied: \(copied.count)

        Paths are redacted: the home folder appears as "~".
        Nothing has been sent. Review this folder before you share it.

        """
        for name in copied { summary += "- \(name)\n" }
        try summary.write(to: bundle.appending(path: "README.md"), atomically: true, encoding: .utf8)
        log.info("Crash bundle written with \(copied.count) files")
        return bundle
    }
}

// MARK: - Backup format

struct BackupDocument: Codable {
    let format: String
    let version: Int
    let createdAt: Date
    let projects: [ProjectBackup]
    let users: [UserBackup]
}

struct ProjectBackup: Codable {
    let id: UUID
    let name: String
    let key: String
    let category: String
    let lead: String
    let description: String
    let createdAt: Date
    let requiresChangeRequestApproval: Bool
    let sprints: [SprintBackup]
    let programIncrements: [ProgramBackup]
    let items: [ItemBackup]

    init(_ project: Project) {
        id = project.id
        name = project.name
        key = project.key
        category = project.category
        lead = project.lead
        description = project.projectDescription
        createdAt = project.createdAt
        requiresChangeRequestApproval = project.requiresChangeRequestApproval
        sprints = project.sprints.map(SprintBackup.init)
        programIncrements = project.programIncrements.map(ProgramBackup.init)
        items = project.items.sorted { $0.numericId < $1.numericId }.map(ItemBackup.init)
    }
}

struct SprintBackup: Codable {
    let id: UUID
    let name: String
    let goal: String
    let startDate: Date
    let endDate: Date
    let state: String

    init(_ sprint: Sprint) {
        id = sprint.id
        name = sprint.name
        goal = sprint.goal
        startDate = sprint.startDate
        endDate = sprint.endDate
        state = sprint.state.rawValue
    }
}

struct ProgramBackup: Codable {
    let id: UUID
    let name: String
    let startDate: Date
    let endDate: Date

    init(_ program: ProgramIncrement) {
        id = program.id
        name = program.name
        startDate = program.startDate
        endDate = program.endDate
    }
}

struct ItemBackup: Codable {
    let id: UUID
    let itemKey: String
    let numericId: Int
    let type: String
    let summary: String
    let details: String
    let status: String
    let priority: String
    let resolution: String
    let labels: [String]
    let assignee: String
    let reporter: String
    let creator: String
    let createdAt: Date
    let updatedAt: Date
    let dueDate: Date?
    let targetStart: Date?
    let targetEnd: Date?
    let parentKey: String?
    let sprintName: String?
    /// Type-specific values, keyed by field name. Empty values are left out.
    let typeFields: [String: String]
    let comments: [CommentBackup]
    let activity: [ActivityBackup]

    init(_ item: WorkItem) {
        id = item.id
        itemKey = item.itemKey
        numericId = item.numericId
        type = item.type.rawValue
        summary = item.summary
        details = item.details
        status = item.status.rawValue
        priority = item.priority.rawValue
        resolution = item.resolution.rawValue
        labels = item.labels
        assignee = item.assignee
        reporter = item.reporter
        creator = item.creator
        createdAt = item.createdAt
        updatedAt = item.updatedAt
        dueDate = item.dueDate
        targetStart = item.targetStart
        targetEnd = item.targetEnd
        parentKey = item.parent?.itemKey
        sprintName = item.sprint?.name
        typeFields = ItemBackup.typeFields(of: item)
        comments = item.comments.sorted { $0.createdAt < $1.createdAt }.map(CommentBackup.init)
        activity = item.activityLogs.sorted { $0.timestamp < $1.timestamp }.map(ActivityBackup.init)
    }

    static func typeFields(of item: WorkItem) -> [String: String] {
        let values: [String: String] = [
            "goal": item.goal,
            "userStory": item.userStory,
            "acceptanceCriteria": item.acceptanceCriteria,
            "storyPoints": item.storyPoints.map { String($0) } ?? "",
            "hoursEstimate": item.hoursEstimate.map { String($0) } ?? "",
            "stepsToReproduce": item.stepsToReproduce,
            "expectedResult": item.expectedResult,
            "actualResult": item.actualResult,
            "affectedVersion": item.affectedVersion,
            "severity": item.severity?.rawValue ?? "",
            "changeReason": item.changeReason,
            "changeImpact": item.changeImpact,
            "changeRisk": item.changeRisk,
            "rollbackPlan": item.rollbackPlan,
            "approver": item.approver,
            "approvedBy": item.approvedBy,
            "approvedAt": item.approvedAt.map { $0.formatted(.iso8601) } ?? "",
            "plannedDate": item.plannedDate.map { $0.formatted(.iso8601) } ?? "",
            "schedule": item.schedule,
            "inputsOutputs": item.inputsOutputs,
            "runbookLink": item.runbookLink,
            "environment": item.environment,
            "securityLevel": item.securityLevel
        ]
        return values.filter { !$0.value.isEmpty }
    }
}

struct CommentBackup: Codable {
    let body: String
    let author: String
    let createdAt: Date

    init(_ comment: ItemComment) {
        body = comment.body
        author = comment.author
        createdAt = comment.createdAt
    }
}

struct ActivityBackup: Codable {
    let field: String
    let oldValue: String
    let newValue: String
    let author: String
    let timestamp: Date

    init(_ entry: ActivityLog) {
        field = entry.field
        oldValue = entry.oldValue
        newValue = entry.newValue
        author = entry.author
        timestamp = entry.timestamp
    }
}

/// Accounts without credentials: no password hash, salt, or iteration count.
struct UserBackup: Codable {
    let username: String
    let displayName: String
    let role: String
    let isActive: Bool
    let createdAt: Date

    init(_ user: AppUser) {
        username = user.username
        displayName = user.displayName
        role = user.role.rawValue
        isActive = user.isActive
        createdAt = user.createdAt
    }
}
