import Foundation
import SwiftData
import OSLog

/// Full backup and recovery of Kyjue's data and app settings.
///
/// Backups are JSON files in ~/Documents/kyjue-admin/backups, outside the app, so they survive a reinstall.
/// Passwords, salts, iteration counts, and agent tokens are never written. Accounts are listed in a backup
/// but not restored, because their passwords are not in it; the restore report names them.
@MainActor
enum BackupService {
    static let format = "kyjue-backup"
    /// Version 2 adds app settings, dependency links, sort order, watchers, and sprint-to-program links.
    /// Version 1 files can still be restored; the new fields are optional.
    static let currentVersion = 2
    static let filePrefix = "kyjue-backup-"
    private static let log = Logger(subsystem: "org.kyjue", category: "backup")

    // MARK: - Create

    static func makeBackup(
        context: ModelContext,
        selected: Project?,
        options: BackupOptions,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) throws -> URL {
        try AdminService.requireAdministrator()
        let all = try context.fetch(FetchDescriptor<Project>(sortBy: [SortDescriptor(\.name)]))
        let projects = options.scope == .allProjects ? all : all.filter { $0.id == selected?.id }
        let users = try context.fetch(FetchDescriptor<AppUser>(sortBy: [SortDescriptor(\.username)]))
        let document = BackupDocument(
            format: format,
            version: currentVersion,
            createdAt: now,
            projects: projects.map { ProjectBackup($0, options: options) },
            users: users.map(UserBackup.init),
            settings: options.includeSettings ? AppSettingsBackup.capture(from: defaults) : nil
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let url = try AdminService.folderURL(.backups)
            .appending(path: "\(filePrefix)\(AdminService.stamp(now)).json")
        try encoder.encode(document).write(to: url, options: .atomic)
        try pruneBackups(keep: options.keepLatest)
        log.info("Backup written: \(url.lastPathComponent, privacy: .public)")
        return url
    }

    /// Backup files in the backups folder, newest first.
    static func backupFiles() -> [URL] {
        AdminService.files(in: .backups).filter {
            $0.lastPathComponent.hasPrefix(filePrefix) && $0.pathExtension == "json"
        }
    }

    /// Deletes the oldest Kyjue backup files beyond the number to keep. Only files this service made are touched.
    static func pruneBackups(keep: Int) throws {
        try AdminService.requireAdministrator()
        for url in backupFiles().dropFirst(max(keep, 1)) {
            try FileManager.default.removeItem(at: url)
        }
    }

    // MARK: - Restore

    /// Reads a backup and adds its contents to this Mac.
    /// - Existing projects, items, and accounts are not changed or removed. Restore only adds projects.
    /// - A project keeps its original name and key when no project with that key exists and `keepOriginalNames` is on.
    ///   Otherwise it is added as "<name> (restored)".
    /// - App settings are written back when the backup has them and `restoreSettings` is on. They replace the
    ///   current values, which are saved first as one undoable Change History entry.
    /// - Accounts are never restored. The report lists the ones that are missing here.
    static func restore(
        from url: URL,
        options: RestoreOptions,
        context: ModelContext,
        defaults: UserDefaults = .standard,
        reloadAppearance: Bool = true
    ) throws -> RestoreReport {
        try AdminService.requireAdministrator()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let document = try decoder.decode(BackupDocument.self, from: Data(contentsOf: url))
        guard document.format == format, (1...currentVersion).contains(document.version) else {
            throw AdminError.unsupportedBackup
        }

        var report = RestoreReport()
        var projectIDMap: [String: String] = [:]
        let existingKeys = Set(try context.fetch(FetchDescriptor<Project>()).map(\.key))

        do {
            for backup in document.projects {
                let keyIsFree = !existingKeys.contains(backup.key)
                let keepName = options.keepOriginalNames && keyIsFree
                let name = keepName ? backup.name : "\(backup.name) (restored)"
                let project = try restoreProject(backup, name: name, context: context)
                projectIDMap[backup.id.uuidString] = project.id.uuidString
                report.projects.append(name)
                if !keepName { report.copies.append(name) }
            }

            if options.restoreSettings, let settings = document.settings {
                // Save the current values before anything is overwritten, as one undoable entry.
                // Encoding happens inside this do block, so a failure here rolls back the projects too.
                let steps = try AppSettingsBackup.undoSteps(for: settings, in: defaults)
                if !steps.isEmpty {
                    ChangeHistory.shared.record(
                        "Replaced app settings with the settings in \(url.lastPathComponent)",
                        actor: WorkItemService.currentUser,
                        steps: steps
                    )
                }
                AppSettingsBackup.restore(settings, into: defaults) { projectIDMap[$0] }
                if reloadAppearance { AppearanceStore.shared.reloadFromDefaults() }
                report.settingsRestored = true
            }

            let existingUsers = Set(try context.fetch(FetchDescriptor<AppUser>()).map(\.username))
            report.accountsNotRestored = document.users
                .map(\.username)
                .filter { !existingUsers.contains($0) }

            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        log.info("Restored \(report.projects.count) projects; settings: \(report.settingsRestored)")
        return report
    }

    /// Builds one project and everything in it. Returns the new project.
    private static func restoreProject(_ backup: ProjectBackup, name: String, context: ModelContext) throws -> Project {
        let project = Project(name: name, key: backup.key, category: backup.category, lead: backup.lead, projectDescription: backup.description)
        project.createdAt = backup.createdAt
        project.requiresChangeRequestApproval = backup.requiresChangeRequestApproval
        context.insert(project)

        var programsByID: [UUID: ProgramIncrement] = [:]
        for programBackup in backup.programIncrements {
            let program = ProgramIncrement(name: programBackup.name, startDate: programBackup.startDate)
            program.endDate = programBackup.endDate
            program.project = project
            context.insert(program)
            programsByID[programBackup.id] = program
        }

        var sprintsByID: [UUID: Sprint] = [:]
        for sprintBackup in backup.sprints {
            let sprint = Sprint(name: sprintBackup.name, startDate: sprintBackup.startDate, lengthDays: SprintCadence.sprintLengthDays)
            sprint.endDate = sprintBackup.endDate
            sprint.goal = sprintBackup.goal
            sprint.state = SprintState(rawValue: sprintBackup.state) ?? .future
            sprint.project = project
            if let programID = sprintBackup.programID { sprint.program = programsByID[programID] }
            context.insert(sprint)
            sprintsByID[sprintBackup.id] = sprint
        }

        var itemsByKey: [String: WorkItem] = [:]
        var highest = 0
        for itemBackup in backup.items {
            let item = WorkItem(
                itemKey: itemBackup.itemKey,
                numericId: itemBackup.numericId,
                summary: itemBackup.summary,
                details: itemBackup.details,
                type: WorkItemType(rawValue: itemBackup.type) ?? .task,
                status: WorkItemStatus(rawValue: itemBackup.status) ?? .todo,
                priority: WorkItemPriority(rawValue: itemBackup.priority) ?? .medium,
                assignee: itemBackup.assignee,
                reporter: itemBackup.reporter,
                creator: itemBackup.creator,
                labels: itemBackup.labels,
                dueDate: itemBackup.dueDate
            )
            item.resolution = WorkItemResolution(rawValue: itemBackup.resolution) ?? .none
            item.resolutionDate = itemBackup.resolutionDate
            item.closeStatement = itemBackup.closeStatement ?? ""
            item.createdAt = itemBackup.createdAt
            item.updatedAt = itemBackup.updatedAt
            item.targetStart = itemBackup.targetStart
            item.targetEnd = itemBackup.targetEnd
            item.sortOrder = itemBackup.sortOrder ?? item.sortOrder
            item.watchers = itemBackup.watchers ?? []
            item.voterCount = itemBackup.voterCount ?? 0
            applyTypeFields(itemBackup.typeFields, to: item)
            item.project = project
            if let sprintID = itemBackup.sprintID, let sprint = sprintsByID[sprintID] {
                item.sprint = sprint
            } else if let sprintName = itemBackup.sprintName {
                item.sprint = project.sprints.first { $0.name == sprintName }
            }
            context.insert(item)
            itemsByKey[itemBackup.itemKey] = item
            highest = max(highest, itemBackup.numericId)

            for commentBackup in itemBackup.comments {
                let comment = ItemComment(body: commentBackup.body, author: commentBackup.author)
                comment.createdAt = commentBackup.createdAt
                context.insert(comment)
                comment.item = item
            }
            for entryBackup in itemBackup.activity {
                let entry = ActivityLog(field: entryBackup.field, oldValue: entryBackup.oldValue, newValue: entryBackup.newValue, author: entryBackup.author)
                entry.timestamp = entryBackup.timestamp
                context.insert(entry)
                entry.item = item
            }
        }

        for itemBackup in backup.items {
            guard let item = itemsByKey[itemBackup.itemKey] else { continue }
            if let parentKey = itemBackup.parentKey { item.parent = itemsByKey[parentKey] }
        }

        for linkBackup in backup.links ?? [] {
            guard let source = itemsByKey[linkBackup.sourceKey],
                  let target = itemsByKey[linkBackup.targetKey] else { continue }
            let link = WorkItemLink(type: linkBackup.type, source: source, target: target)
            link.createdAt = linkBackup.createdAt
            context.insert(link)
        }

        project.nextItemNumber = max(backup.nextItemNumber ?? 1, highest + 1)
        return project
    }

    private static func applyTypeFields(_ fields: [String: String], to item: WorkItem) {
        item.goal = fields["goal"] ?? ""
        item.userStory = fields["userStory"] ?? ""
        item.acceptanceCriteria = fields["acceptanceCriteria"] ?? ""
        item.storyPoints = fields["storyPoints"].flatMap { Int($0) }
        item.hoursEstimate = fields["hoursEstimate"].flatMap { Double($0) }
        item.stepsToReproduce = fields["stepsToReproduce"] ?? ""
        item.expectedResult = fields["expectedResult"] ?? ""
        item.actualResult = fields["actualResult"] ?? ""
        item.affectedVersion = fields["affectedVersion"] ?? ""
        item.severity = fields["severity"].flatMap { BugSeverity(rawValue: $0) }
        item.changeReason = fields["changeReason"] ?? ""
        item.changeImpact = fields["changeImpact"] ?? ""
        item.changeRisk = fields["changeRisk"] ?? ""
        item.rollbackPlan = fields["rollbackPlan"] ?? ""
        item.approver = fields["approver"] ?? ""
        item.approvedBy = fields["approvedBy"] ?? ""
        item.approvedAt = fields["approvedAt"].flatMap { try? Date($0, strategy: .iso8601) }
        item.plannedDate = fields["plannedDate"].flatMap { try? Date($0, strategy: .iso8601) }
        item.schedule = fields["schedule"] ?? ""
        item.inputsOutputs = fields["inputsOutputs"] ?? ""
        item.runbookLink = fields["runbookLink"] ?? ""
        item.environment = fields["environment"] ?? ""
        item.securityLevel = fields["securityLevel"] ?? ""
    }
}

// MARK: - Options and report

/// What a backup includes and how many to keep.
struct BackupOptions: Sendable {
    enum Scope: String, CaseIterable, Identifiable, Sendable {
        case allProjects, selectedProject
        var id: String { rawValue }
        var title: String {
            switch self {
            case .allProjects: "All projects"
            case .selectedProject: "Selected project only"
            }
        }
    }

    var scope: Scope = .allProjects
    var includeComments = true
    var includeHistory = true
    var includeSettings = true
    var keepLatest = 10
}

/// How a restore treats names and settings.
struct RestoreOptions: Sendable {
    /// Keep the original name when no project with the same key exists. Off means always add a "(restored)" copy.
    var keepOriginalNames = true
    var restoreSettings = true
}

/// What a restore did, shown to the administrator.
struct RestoreReport: Equatable, Sendable {
    var projects: [String] = []
    var copies: [String] = []
    var settingsRestored = false
    var accountsNotRestored: [String] = []

    var summary: String {
        var lines: [String] = []
        lines.append(projects.isEmpty ? "No projects were in the backup." : "Restored: \(projects.joined(separator: ", ")).")
        if !copies.isEmpty { lines.append("Added as copies because the key was already in use: \(copies.joined(separator: ", ")).") }
        lines.append(settingsRestored ? "App settings were restored." : "App settings were not restored.")
        if !accountsNotRestored.isEmpty {
            lines.append("Accounts not restored (passwords are never in a backup). Create them again in Settings → Users: \(accountsNotRestored.joined(separator: ", ")).")
        }
        return lines.joined(separator: "\n")
    }
}

enum AdminError: LocalizedError {
    case unsupportedBackup
    case notAdministrator

    var errorDescription: String? {
        switch self {
        case .unsupportedBackup: "This file is not a Kyjue backup this version can read."
        case .notAdministrator: "Only an administrator can do this."
        }
    }
}

// MARK: - Backup format

struct BackupDocument: Codable {
    let format: String
    let version: Int
    let createdAt: Date
    let projects: [ProjectBackup]
    let users: [UserBackup]
    /// Version 2 and later. Missing in version 1 files.
    let settings: SettingsBackup?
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
    let nextItemNumber: Int?
    let sprints: [SprintBackup]
    let programIncrements: [ProgramBackup]
    let items: [ItemBackup]
    /// Dependency links between items. Version 2 and later.
    let links: [LinkBackup]?

    init(_ project: Project, options: BackupOptions) {
        id = project.id
        name = project.name
        key = project.key
        category = project.category
        lead = project.lead
        description = project.projectDescription
        createdAt = project.createdAt
        requiresChangeRequestApproval = project.requiresChangeRequestApproval
        nextItemNumber = project.nextItemNumber
        sprints = project.sprints.map(SprintBackup.init)
        programIncrements = project.programIncrements.map(ProgramBackup.init)
        items = project.items.sorted { $0.numericId < $1.numericId }.map {
            ItemBackup($0, includeComments: options.includeComments, includeHistory: options.includeHistory)
        }
        links = project.items
            .flatMap(\.outgoingLinks)
            .sorted { $0.createdAt < $1.createdAt }
            .compactMap(LinkBackup.init)
    }
}

struct LinkBackup: Codable {
    let type: WorkItemLinkType
    let sourceKey: String
    let targetKey: String
    let createdAt: Date

    init?(_ link: WorkItemLink) {
        guard let source = link.source, let target = link.target else { return nil }
        type = link.type
        sourceKey = source.itemKey
        targetKey = target.itemKey
        createdAt = link.createdAt
    }
}

struct SprintBackup: Codable {
    let id: UUID
    let name: String
    let goal: String
    let startDate: Date
    let endDate: Date
    let state: String
    /// Version 2 and later.
    let programID: UUID?

    init(_ sprint: Sprint) {
        id = sprint.id
        name = sprint.name
        goal = sprint.goal
        startDate = sprint.startDate
        endDate = sprint.endDate
        state = sprint.state.rawValue
        programID = sprint.program?.id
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
    /// Version 2 and later.
    let resolutionDate: Date?
    let labels: [String]
    let assignee: String
    let reporter: String
    let creator: String
    /// Version 2 and later.
    let watchers: [String]?
    let voterCount: Int?
    let sortOrder: Double?
    let createdAt: Date
    let updatedAt: Date
    let dueDate: Date?
    /// Version 3 and later. Absent in older backups.
    let closeStatement: String?
    let targetStart: Date?
    let targetEnd: Date?
    let parentKey: String?
    let sprintID: UUID?
    let sprintName: String?
    /// Type-specific values, keyed by field name. Empty values are left out.
    let typeFields: [String: String]
    let comments: [CommentBackup]
    let activity: [ActivityBackup]

    init(_ item: WorkItem, includeComments: Bool = true, includeHistory: Bool = true) {
        id = item.id
        itemKey = item.itemKey
        numericId = item.numericId
        type = item.type.rawValue
        summary = item.summary
        details = item.details
        status = item.status.rawValue
        priority = item.priority.rawValue
        resolution = item.resolution.rawValue
        resolutionDate = item.resolutionDate
        labels = item.labels
        assignee = item.assignee
        reporter = item.reporter
        creator = item.creator
        watchers = item.watchers
        voterCount = item.voterCount
        sortOrder = item.sortOrder
        createdAt = item.createdAt
        updatedAt = item.updatedAt
        dueDate = item.dueDate
        closeStatement = item.closeStatement
        targetStart = item.targetStart
        targetEnd = item.targetEnd
        parentKey = item.parent?.itemKey
        sprintID = item.sprint?.id
        sprintName = item.sprint?.name
        typeFields = ItemBackup.typeFields(of: item)
        comments = includeComments ? item.comments.sorted { $0.createdAt < $1.createdAt }.map(CommentBackup.init) : []
        activity = includeHistory ? item.activityLogs.sorted { $0.timestamp < $1.timestamp }.map(ActivityBackup.init) : []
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
    let logoAnimationEnabled: Bool?

    init(_ user: AppUser) {
        username = user.username
        displayName = user.displayName
        role = user.role.rawValue
        isActive = user.isActive
        createdAt = user.createdAt
        logoAnimationEnabled = user.logoAnimationEnabled
    }
}
