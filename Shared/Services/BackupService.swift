import Foundation
import SwiftData
import OSLog

/// Full backup and recovery of Kyjue's data and app settings.
///
/// Backups are JSON files in ~/Documents/kyjue-admin/backups, outside the app, so they survive a reinstall.
/// Passwords, salts, iteration counts, and agent tokens are never written. A restore recreates the accounts
/// that are missing on this Mac, and the administrator doing the restore sets a new password for each one.
@MainActor
enum BackupService {
    static let format = "kyjue-backup"
    /// Version 2 adds app settings, dependency links, sort order, watchers, and sprint-to-program links.
    /// Version 3 adds the archived flag on items, the Timeline OBE answer on accounts, and close statements.
    /// Version 4 adds each account's Home card layout (`cardLayoutJSON`).
    /// Version 1 to 3 files can still be restored; the new fields are optional.
    static let currentVersion = 4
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
        let url = try writeBackup(
            context: context, selected: selected, options: options,
            defaults: defaults, now: now, fileNamePrefix: filePrefix
        )
        try pruneBackups(keep: options.keepLatest)
        log.info("Backup written: \(url.lastPathComponent, privacy: .public)")
        return url
    }

    /// Writes one backup file with the given name prefix. Does not prune. Manual backups prune in `makeBackup`.
    /// Automatic backups (AutoBackupService) use their own prefix and limit, so they never touch manual files.
    static func writeBackup(
        context: ModelContext,
        selected: Project?,
        options: BackupOptions,
        defaults: UserDefaults = .standard,
        now: Date = .now,
        fileNamePrefix: String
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
            .appending(path: "\(fileNamePrefix)\(AdminService.stamp(now)).json")
        try encoder.encode(document).write(to: url, options: .atomic)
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
    /// - An account in the backup that already exists here (same username) is skipped and not changed at all. Its
    ///   Timeline OBE answer, Home card layout, role, display name, active flag, and password stay as they are.
    ///   Skipped accounts are counted in the report.
    /// - An account in the backup that does not exist here is created, but only when `newAccountPasswords` has a
    ///   password for it. The password is the one the administrator set during the restore. The backup holds no
    ///   password. Accounts without a password are listed in the report as not created.
    /// - Archived items (and OBE or Canceled items restored as archived) whose retention has already expired are
    ///   skipped and counted in the report, so they are never purged the moment they come back.
    static func restore(
        from url: URL,
        options: RestoreOptions,
        context: ModelContext,
        defaults: UserDefaults = .standard,
        reloadAppearance: Bool = true,
        now: Date = .now
    ) throws -> RestoreReport {
        try AdminService.requireAdministrator()
        let document = try load(url)
        // Checks every account the restore would create before anything is changed, so a bad account stops the
        // whole restore with no settings, database, or file changes.
        try validateAccountsToCreate(document, options: options, context: context, actor: AuthSession.shared.current)

        var report = RestoreReport()
        var projectIDMap: [String: String] = [:]
        let existingKeys = Set(try context.fetch(FetchDescriptor<Project>()).map(\.key))

        do {
            for backup in document.projects {
                let keyIsFree = !existingKeys.contains(backup.key)
                let keepName = options.keepOriginalNames && keyIsFree
                let name = keepName ? backup.name : "\(backup.name) (restored)"
                let project = try restoreProject(
                    backup,
                    name: name,
                    context: context,
                    archivedAndClosed: options.archivedAndClosedItems,
                    now: now,
                    report: &report
                )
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

            let accountsByName = Dictionary(
                try context.fetch(FetchDescriptor<AppUser>()).map { ($0.username, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            // Accounts missing on this Mac are created with the password the administrator set for each one.
            // createAccount checks the role's minimum length and the confirmation, as it does for any new account.
            let actor = AuthSession.shared.current
            for userBackup in document.users where accountsByName[userBackup.username] == nil {
                guard let secret = options.newAccountPasswords[userBackup.username] else { continue }
                // A backup file never creates an administrator (owner decision 2026-12-07).
                guard (AccountRole(rawValue: userBackup.role) ?? .user) != .administrator else { continue }
                let account = try AuthService.createAccount(
                    username: userBackup.username,
                    displayName: userBackup.displayName,
                    role: AccountRole(rawValue: userBackup.role) ?? .user,
                    secret: secret,
                    confirmation: secret, // The restore sheet already checked that both entries matched.
                    by: actor,
                    context: context
                )
                account.isActive = userBackup.isActive
                account.logoAnimationEnabled = userBackup.logoAnimationEnabled ?? true
                account.showOBEAndCanceledOnTimeline = userBackup.showOBEAndCanceledOnTimeline
                if let layout = userBackup.cardLayoutJSON, !layout.isEmpty { account.cardLayoutJSON = layout }
                report.accountsCreated.append(account.username)
            }
            // An existing account with the same username is never changed by a restore: its Timeline answer, Home card
            // layout, role, display name, and active flag stay as they are. It is only counted as skipped.
            // accountsByName was read before the loop above, so accounts created in this restore are not in it.
            for userBackup in document.users where accountsByName[userBackup.username] != nil {
                report.accountsSkippedExisting.append(userBackup.username)
            }
            report.accountsNotRestored = document.users
                .map(\.username)
                .filter { accountsByName[$0] == nil && !report.accountsCreated.contains($0) }

            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        log.info("Restored \(report.projects.count) projects; settings: \(report.settingsRestored)")
        return report
    }

    /// Files the Restore list offers: manual backups and automatic backups, newest first. Changes nothing.
    /// Pruning still uses `backupFiles()` only, so it never deletes an automatic backup.
    static func restorableBackupFiles() -> [URL] {
        AdminService.files(in: .backups).filter {
            $0.pathExtension == "json"
                && ($0.lastPathComponent.hasPrefix(filePrefix) || $0.lastPathComponent.hasPrefix(AutoBackupService.filePrefix))
        }
    }

    /// Reads and checks a backup file. Used by restore and by the restore sheet's count, so both agree.
    private static func load(_ url: URL) throws -> BackupDocument {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let document = try decoder.decode(BackupDocument.self, from: Data(contentsOf: url))
        guard document.format == format, (1...currentVersion).contains(document.version) else {
            throw AdminError.unsupportedBackup
        }
        return document
    }

    /// Checks the accounts that a restore would create, with the same rules as AuthService.createAccount: the actor
    /// and bootstrap rules, the username rule (after trimming and lowercasing), the username being free (including
    /// duplicates inside the file), and the role's minimum password length. Throws the first problem found.
    /// Changes nothing. Accounts with no password in `options` are not created, so they are not checked.
    private static func validateAccountsToCreate(
        _ document: BackupDocument,
        options: RestoreOptions,
        context: ModelContext,
        actor: AppUser?
    ) throws {
        let existingNames = Set(try context.fetch(FetchDescriptor<AppUser>()).map(\.username))
        var hasAccounts = !existingNames.isEmpty
        var namesToCreate = Set<String>()
        for userBackup in document.users where !existingNames.contains(userBackup.username) {
            guard let secret = options.newAccountPasswords[userBackup.username] else { continue }
            let role = AccountRole(rawValue: userBackup.role) ?? .user
            // A backup file never creates an administrator (owner decision 2026-12-07). Skipped entries stay in "not restored".
            guard role != .administrator else { continue }
            func reject(_ reason: AuthService.AuthError) -> AccountRestoreError {
                AccountRestoreError(username: userBackup.username, reason: reason.errorDescription ?? "")
            }
            if hasAccounts, actor?.role.canManageAccounts != true { throw reject(.notAllowed) }
            if !hasAccounts, role != .administrator { throw reject(.notAllowed) }

            let name = userBackup.username.trimmed.lowercased()
            guard AuthService.isValidUsername(name) else { throw reject(.invalidUsername) }
            guard !existingNames.contains(name), !namesToCreate.contains(name) else { throw reject(.usernameTaken) }
            guard secret.count >= role.minimumSecretLength else { throw reject(.secretTooShort(role.minimumSecretLength)) }
            namesToCreate.insert(name)
            hasAccounts = true
        }
    }

    /// Accounts in a backup file whose username is not on this Mac. The restore sheet asks for a new password for each.
    /// Changes nothing.
    static func accountsToCreate(in url: URL, context: ModelContext) throws -> [UserBackup] {
        let existing = Set(try context.fetch(FetchDescriptor<AppUser>()).map(\.username))
        return try load(url).users.filter { !existing.contains($0.username) }
    }

    /// Counts the archived and OBE or Canceled items in a backup file. Changes nothing. Shown before a restore.
    static func archivedAndClosedCount(in url: URL) throws -> ArchivedAndClosedCount {
        archivedAndClosedCount(inDocument: try load(url))
    }

    static func archivedAndClosedCount(inDocument document: BackupDocument) -> ArchivedAndClosedCount {
        var count = ArchivedAndClosedCount()
        for item in document.projects.flatMap(\.items) where item.isArchivedOrClosed {
            if item.archived == true { count.archived += 1 } else { count.closed += 1 }
        }
        return count
    }

    /// Builds one project and everything in it. Returns the new project.
    private static func restoreProject(
        _ backup: ProjectBackup,
        name: String,
        context: ModelContext,
        archivedAndClosed choice: ArchivedAndClosedChoice,
        now: Date,
        report: inout RestoreReport
    ) throws -> Project {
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
            sprint.closedAt = sprintBackup.closedAt
            sprint.project = project
            if let programID = sprintBackup.programID { sprint.program = programsByID[programID] }
            context.insert(sprint)
            sprintsByID[sprintBackup.id] = sprint
        }

        var itemsByKey: [String: WorkItem] = [:]
        var highest = 0
        for itemBackup in backup.items {
            // Numbers are reserved even for skipped items, so no later item reuses one.
            highest = max(highest, itemBackup.numericId)
            let affected = itemBackup.isArchivedOrClosed
            if affected && choice == .skip {
                report.skippedArchivedOrClosed += 1
                continue
            }
            // Restored as archived, so the retention rule would apply at once. An expired item is skipped instead.
            if affected && isExpired(itemBackup, in: backup, now: now) {
                report.skippedExpired += 1
                continue
            }
            if affected { report.restoredAsArchived += 1 }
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
            // Restored as archived: kept and hidden. Every other item is restored unarchived, as before.
            item.archived = affected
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

    /// True when a backed-up item's retention has already run out. Uses ArchiveRetentionRules for the date.
    /// The sprint's close date is `closedAt`; a backup without it falls back to the sprint's `endDate`.
    private static func isExpired(_ item: ItemBackup, in backup: ProjectBackup, now: Date) -> Bool {
        let sprint: SprintBackup?
        if let sprintID = item.sprintID, let found = backup.sprints.first(where: { $0.id == sprintID }) {
            sprint = found
        } else if let sprintName = item.sprintName {
            sprint = backup.sprints.first { $0.name == sprintName }
        } else {
            sprint = nil
        }
        guard let sprint else { return false }
        let piEnd = sprint.programID.flatMap { programID in backup.programIncrements.first { $0.id == programID }?.endDate }
        guard let expiry = ArchiveRetentionRules.expiryDate(sprintEnd: sprint.closedAt ?? sprint.endDate, piEnd: piEnd) else {
            return false
        }
        return now >= expiry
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
    /// What happens to archived and OBE or Canceled items. Chosen in RestoreArchivedSheet; ignored when the backup has none.
    var archivedAndClosedItems: ArchivedAndClosedChoice = .restoreAsArchived
    /// New passwords for accounts that the restore creates, keyed by username. Set in RestoreAccountsSheet by the
    /// administrator doing the restore. An account with no entry is not created.
    var newAccountPasswords: [String: String] = [:]
}

/// What a restore does with archived and OBE or Canceled items. The restore sheet is the only place that picks it.
enum ArchivedAndClosedChoice: String, CaseIterable, Sendable {
    /// Restored with the archived flag set: kept, hidden, and listed in the Administrator panel's Archived section. The default.
    case restoreAsArchived
    /// Left out of the restore. Items that pointed at a skipped parent are restored without that parent; links to them are left out.
    case skip
}

/// How many archived and OBE or Canceled items a backup holds. An item is counted once: archived items are never counted again as closed.
struct ArchivedAndClosedCount: Equatable, Sendable {
    /// Items with the archived flag set.
    var archived = 0
    /// OBE or Canceled items that are not archived.
    var closed = 0
    var total: Int { archived + closed }
}

/// What a restore did, shown to the administrator.
struct RestoreReport: Equatable, Sendable {
    var projects: [String] = []
    var copies: [String] = []
    var settingsRestored = false
    /// Accounts in the backup that did not exist here and were created with the password the administrator set.
    var accountsCreated: [String] = []
    /// Accounts in the backup that do not exist here and were not created, because no password was set for them.
    var accountsNotRestored: [String] = []
    /// Archived and OBE or Canceled items restored with the archived flag set.
    var restoredAsArchived = 0
    /// Archived and OBE or Canceled items left out because the user chose Skip.
    var skippedArchivedOrClosed = 0
    /// Archived and OBE or Canceled items left out because their retention had already expired.
    var skippedExpired = 0
    /// Accounts in the backup whose username already exists on this Mac. Skipped entirely: nothing about them is changed.
    var accountsSkippedExisting: [String] = []

    var summary: String {
        var lines: [String] = []
        lines.append(projects.isEmpty ? "No projects were in the backup." : "Restored: \(projects.joined(separator: ", ")).")
        if !copies.isEmpty { lines.append("Added as copies because the key was already in use: \(copies.joined(separator: ", ")).") }
        if restoredAsArchived > 0 { lines.append("Archived or closed items restored as archived (hidden): \(restoredAsArchived).") }
        if skippedArchivedOrClosed > 0 { lines.append("Archived or closed items skipped: \(skippedArchivedOrClosed).") }
        if skippedExpired > 0 {
            lines.append("Archived items skipped because their retention had expired: \(skippedExpired). They were not restored, so they were not deleted.")
        }
        lines.append(settingsRestored ? "App settings were restored." : "App settings were not restored.")
        if !accountsSkippedExisting.isEmpty {
            lines.append("Existing accounts skipped and left unchanged (same username on this Mac): \(accountsSkippedExisting.count) (\(accountsSkippedExisting.joined(separator: ", "))).")
        }
        if !accountsCreated.isEmpty {
            lines.append("Accounts created with the password you set during the restore: \(accountsCreated.joined(separator: ", ")).")
        }
        if !accountsNotRestored.isEmpty {
            lines.append("Accounts not created (no password was set for them): \(accountsNotRestored.joined(separator: ", ")).")
        }
        return lines.joined(separator: "\n")
    }
}

/// Raised before a restore changes anything, when an account in the backup could not be created with its password.
struct AccountRestoreError: LocalizedError {
    let username: String
    let reason: String

    var errorDescription: String? {
        "Restore stopped before any change. The account \"\(username)\" cannot be created: \(reason)"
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
    /// Absent in older backups and nil for a sprint that was never closed. Expiry falls back to `endDate` when nil.
    let closedAt: Date?

    init(_ sprint: Sprint) {
        id = sprint.id
        name = sprint.name
        goal = sprint.goal
        startDate = sprint.startDate
        endDate = sprint.endDate
        state = sprint.state.rawValue
        programID = sprint.program?.id
        closedAt = sprint.closedAt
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
    /// Version 3 and later. Absent in older backups, which means not archived.
    let archived: Bool?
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
        archived = item.archived
        targetStart = item.targetStart
        targetEnd = item.targetEnd
        parentKey = item.parent?.itemKey
        sprintID = item.sprint?.id
        sprintName = item.sprint?.name
        typeFields = ItemBackup.typeFields(of: item)
        comments = includeComments ? item.comments.sorted { $0.createdAt < $1.createdAt }.map(CommentBackup.init) : []
        activity = includeHistory ? item.activityLogs.sorted { $0.timestamp < $1.timestamp }.map(ActivityBackup.init) : []
    }

    /// True for archived items and for OBE or Canceled items. The restore sheet asks about these.
    var isArchivedOrClosed: Bool {
        archived == true || status == WorkItemStatus.obe.rawValue || status == WorkItemStatus.canceled.rawValue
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
    /// Version 3 and later. The account's answer to the Timeline question about OBE and Canceled items.
    /// nil means not answered yet. Restore applies a non-nil answer to the existing account with the same username.
    let showOBEAndCanceledOnTimeline: Bool?
    /// Version 4 and later. The account's Home card layout as JSON (see HomeCardLayout). nil or empty means not captured
    /// (the default layout). Restore sets it on the existing account with the same username.
    let cardLayoutJSON: String?

    init(_ user: AppUser) {
        username = user.username
        displayName = user.displayName
        role = user.role.rawValue
        isActive = user.isActive
        createdAt = user.createdAt
        logoAnimationEnabled = user.logoAnimationEnabled
        showOBEAndCanceledOnTimeline = user.showOBEAndCanceledOnTimeline
        cardLayoutJSON = user.cardLayoutJSON.isEmpty ? nil : user.cardLayoutJSON
    }
}
