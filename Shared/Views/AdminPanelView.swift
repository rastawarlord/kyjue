import SwiftUI
import SwiftData
#if os(macOS)
import AppKit
#endif

/// Administrator-only panel: project changes, backups, dumps and logs, and crash reports.
/// Every action writes files under ~/Documents/kyjue-admin/. Nothing is sent off the Mac.
struct AdminPanelView: View {
    @Environment(\.modelContext) private var modelContext
    let project: Project?
    let onDeleted: () -> Void

    @State private var message: String?
    @State private var backups: [URL] = []
    @State private var crashReports: [URL] = []
    @State private var lastCrashBundle: URL?
    @State private var confirmingDelete = false
    @State private var renamingProject = false
    @State private var options = BackupOptions()
    @State private var pendingRestore: URL?
    @State private var pendingKeepNames = true
    @State private var restoreSettings = true
    @State private var restoring: WorkItem?
    @State private var archivedPrompt: ArchivedRestorePrompt?
    /// Accounts the restore will create. The sheet asks for a password for each one.
    @State private var accountsPrompt: AccountsRestorePrompt?
    /// The restore waiting for the account passwords. It continues when that sheet closes.
    @State private var resumeAfterAccounts: AccountsRestorePrompt?
    /// Passwords the administrator set for the accounts being created. Used once by the next restore, then cleared.
    @State private var accountPasswords: [String: String] = [:]

    var body: some View {
        Form {
            if let project {
                projectSection(project)
                archivedSection(project)
            } else {
                Section("Project changes") {
                    Text("Create a project to make project changes.").foregroundStyle(.secondary)
                }
            }
            backupOptionsSection
            backupsSection
            restoreSection
            dumpsSection
            crashSection
            if let message {
                Section {
                    Text(message)
                        .font(Appearance.base(.callout))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $renamingProject) {
            if let project {
                RenameProjectSheet(project: project)
            }
        }
        .sheet(item: $restoring) { item in
            ArchiveRestoreSheet(item: item)
        }
        // onDismiss covers Cancel and any other close. Cancel only calls dismiss(), so it never reaches onChoose.
        // A choice has already run performRestore, which takes the passwords first, so clearing again is harmless.
        .sheet(item: $archivedPrompt, onDismiss: { clearAccountPasswords() }) { prompt in
            RestoreArchivedSheet(fileName: prompt.url.lastPathComponent, counts: prompt.counts) { choice in
                archivedPrompt = nil
                performRestore(prompt.url, keepNames: prompt.keepNames, archivedAndClosed: choice)
            }
        }
        .sheet(item: $accountsPrompt) { prompt in
            RestoreAccountsSheet(
                fileName: prompt.url.lastPathComponent,
                accounts: prompt.accounts,
                onRestore: { passwords in
                    accountPasswords = passwords
                    resumeAfterAccounts = prompt
                    accountsPrompt = nil
                },
                onCancel: {
                    accountsPrompt = nil
                    resumeAfterAccounts = nil
                    clearAccountPasswords()
                    message = "Restore cancelled. Nothing was changed."
                }
            )
        }
        // Runs after the accounts sheet has closed, so the archived-items sheet can open without overlapping it.
        .onChange(of: accountsPrompt?.id) { _, newID in
            guard newID == nil, let resume = resumeAfterAccounts else { return }
            resumeAfterAccounts = nil
            continueRestore(resume.url, keepNames: resume.keepNames)
        }
        .onAppear {
            purgeExpiredArchives()
            refresh()
        }
        .alert("Delete this project?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) { deleteProject() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes \(project?.name ?? "the project") and all its work items, sprints, program increments, and custom field definitions. This cannot be undone. Take a backup first.")
        }
        .alert(pendingKeepNames ? "Restore this backup?" : "Restore as copies?", isPresented: Binding(
            get: { pendingRestore != nil },
            set: { if !$0 { pendingRestore = nil } }
        )) {
            Button(pendingKeepNames ? "Restore" : "Restore as Copies") { restorePending() }
            Button("Cancel", role: .cancel) { clearAccountPasswords() }
        } message: {
            Text(restoreMessage)
        }
    }

    // MARK: - Project changes

    private func projectSection(_ project: Project) -> some View {
        Section {
            LabeledContent("Name", value: project.name)
            Button("Rename Project…") { renamingProject = true }
            CommittedTextField(title: "Description", value: project.projectDescription, axis: .vertical, allowEmpty: true, wordLimited: true) { value in
                do {
                    try AdminService.setDescription(project, to: value)
                    saveChanges()
                } catch {
                    message = error.localizedDescription
                }
            }
            LabeledContent("Key", value: project.key)
            LabeledContent("Work items", value: "\(WorkItem.visible(project.items).count)")
            Button("Delete Project…", role: .destructive) { confirmingDelete = true }
        } header: {
            Text("Project changes")
        } footer: {
            Text("The key is fixed, so existing item keys stay valid.")
        }
    }

    // MARK: - Archived items

    /// Archived items (set when their sprint closes) are hidden everywhere else. This is the only place to restore them.
    private func archivedSection(_ project: Project) -> some View {
        let archived = project.items.filter(\.archived).sorted { $0.numericId < $1.numericId }
        return Section {
            if archived.isEmpty {
                Text("No archived items.").foregroundStyle(.secondary)
            } else {
                ForEach(archived) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(item.itemKey).font(Appearance.base(.callout)).monospacedDigit()
                            Text(item.summary).font(Appearance.base(.callout)).lineLimit(1)
                            Spacer()
                            Button("Restore from archive") { restoring = item }
                        }
                        Text(ArchiveRetentionRules.expiryText(for: item))
                            .font(Appearance.base(.caption))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text("Archived")
        } footer: {
            Text("Archived items are hidden from every list, board, and count. Restoring one returns it to the open lists. \(ArchiveRetentionRules.permanentWarning)")
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Backup options

    private var backupOptionsSection: some View {
        Section {
            Picker("Include", selection: $options.scope) {
                ForEach(BackupOptions.Scope.allCases) { Text($0.title).tag($0) }
            }
            .disabled(project == nil)
            Toggle("Comments", isOn: $options.includeComments)
            Toggle("Activity history", isOn: $options.includeHistory)
            Toggle("App settings", isOn: $options.includeSettings)
            Stepper("Keep the newest \(options.keepLatest) backups", value: $options.keepLatest, in: 1...50)
        } header: {
            Text("Backup options")
        } footer: {
            Text("Older backups beyond the number kept are permanently deleted after each new backup. Only files named kyjue-backup-…json are touched.")
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Backups

    private var backupsSection: some View {
        Section {
            Button("Create Backup", systemImage: "externaldrive.badge.plus") {
                run("Backup") { try BackupService.makeBackup(context: modelContext, selected: project, options: options) }
            }
            if backups.isEmpty {
                Text("No backups yet.").foregroundStyle(.secondary)
            } else {
                ForEach(backups.prefix(10), id: \.self) { url in
                    Text(url.lastPathComponent).font(Appearance.base(.callout))
                }
            }
        } header: {
            Text("Backups")
        } footer: {
            Text("A backup holds the chosen projects, items, sprints, and account names and roles. It never holds passwords.")
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Restore

    private var restoreSection: some View {
        Section {
            if backups.isEmpty {
                Text("Create a backup first.").foregroundStyle(.secondary)
            } else {
                Toggle("Restore app settings too", isOn: $restoreSettings)
                ForEach(backups.prefix(10), id: \.self) { url in
                    HStack {
                        Text(url.lastPathComponent).font(Appearance.base(.callout))
                        Spacer()
                        Button("Restore as Copies") { ask(url, keepNames: false) }
                        Button("Restore") { ask(url, keepNames: true) }
                    }
                }
            }
        } header: {
            Text("Restore")
        } footer: {
            Text("Restore keeps each project's name and key when they are free on this Mac. Restore as Copies always adds “(restored)” copies. Existing projects and items are not changed or deleted. Existing accounts (same username) are skipped and not changed at all. Restoring app settings replaces the current ones; the current values are saved in Change History, so the replacement can be undone there. Accounts missing on this Mac are created, and you set a new password for each one, because passwords are never in a backup.")
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Dumps and logs

    private var dumpsSection: some View {
        Section {
            Button("Export Work Items (CSV)", systemImage: "tablecells") {
                guard let project else { return }
                run("CSV dump") { try AdminService.dumpItemsCSV(project) }
            }
            .disabled(project == nil)
            Button("Export Activity Log", systemImage: "list.bullet.rectangle") {
                guard let project else { return }
                run("Activity log") { try AdminService.exportActivityLog(project) }
            }
            .disabled(project == nil)
            #if os(macOS)
            Button("Open Admin Folder", systemImage: "folder") {
                if let root = try? AdminService.folderURL(.backups).deletingLastPathComponent() {
                    NSWorkspace.shared.open(root)
                }
            }
            #endif
        } header: {
            Text("Dumps and logs")
        } footer: {
            Text("Dumps and logs are written to ~/Documents/kyjue-admin/dumps and ~/Documents/kyjue-admin/logs.")
        }
    }

    // MARK: - Crash reports

    private var crashSection: some View {
        Section {
            Button("Create Crash Report Bundle", systemImage: "exclamationmark.triangle") {
                run("Crash report bundle") {
                    let bundle = try AdminService.makeCrashBundle()
                    lastCrashBundle = bundle
                    return bundle
                }
            }
            #if os(macOS)
            Button("Open Pre-filled GitHub Issue", systemImage: "globe") {
                guard let url = AdminService.crashIssueURL(bundleName: lastCrashBundle?.lastPathComponent) else {
                    message = "Could not build the issue link."
                    return
                }
                NSWorkspace.shared.open(url)
                message = "Opened a new GitHub issue in your browser. Review it, attach the bundle, and submit it yourself."
            }
            #endif
            if crashReports.isEmpty {
                Text("No Kyjue crash reports found.").foregroundStyle(.secondary)
            } else {
                ForEach(crashReports.prefix(5), id: \.self) { url in
                    Text(url.lastPathComponent).font(Appearance.base(.callout))
                }
            }
        } header: {
            Text("Crash reports")
        } footer: {
            Text("The bundle copies crash files with your home folder shown as “~”. Nothing is sent automatically. The GitHub button only opens a draft in your browser.")
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Helpers

    /// Runs one admin action, then shows where its file went.
    private func run(_ label: String, _ work: () throws -> URL) {
        do {
            let url = try work()
            message = "\(label) written: \(url.path)"
        } catch {
            message = "\(label) failed: \(error.localizedDescription)"
        }
        refresh()
    }

    private func ask(_ url: URL, keepNames: Bool) {
        pendingKeepNames = keepNames
        pendingRestore = url
    }

    private var restoreMessage: String {
        let file = pendingRestore?.lastPathComponent ?? "this backup"
        let naming = pendingKeepNames
            ? "Projects keep their names when those keys are free here; otherwise they are added as “(restored)” copies."
            : "Every project is added as a “(restored)” copy."
        let settings = restoreSettings
            ? "Current app settings will be replaced by the backup's settings. You can undo this from Change History."
            : "App settings will not change."
        return "\(file) will be added to this Mac. \(naming) \(settings) Existing projects, items, and accounts are not changed or deleted. Accounts missing on this Mac are created, and you set a new password for each one."
    }

    private func restorePending() {
        // A new restore starts with no passwords left over from an earlier one.
        clearAccountPasswords()
        guard let url = pendingRestore else { return }
        pendingRestore = nil
        do {
            let missing = try BackupService.accountsToCreate(in: url, context: modelContext)
            if !missing.isEmpty {
                // Ask for a password for each new account first. continueRestore runs once that sheet closes.
                accountsPrompt = AccountsRestorePrompt(url: url, accounts: missing, keepNames: pendingKeepNames)
                return
            }
            continueRestore(url, keepNames: pendingKeepNames)
        } catch {
            clearAccountPasswords()
            message = "Restore failed: \(error.localizedDescription)"
            refresh()
        }
    }

    /// Asks about archived and OBE or Canceled items when the backup has any, then runs the restore.
    private func continueRestore(_ url: URL, keepNames: Bool) {
        do {
            let counts = try BackupService.archivedAndClosedCount(in: url)
            if counts.total > 0 {
                // Ask first. RestoreArchivedSheet picks the option, and performRestore runs the restore.
                archivedPrompt = ArchivedRestorePrompt(url: url, counts: counts, keepNames: keepNames)
                return
            }
            performRestore(url, keepNames: keepNames, archivedAndClosed: .restoreAsArchived)
        } catch {
            clearAccountPasswords()
            message = "Restore failed: \(error.localizedDescription)"
            refresh()
        }
    }

    /// Drops the typed account passwords. Every path that ends the restore flow without performing it calls this.
    private func clearAccountPasswords() {
        accountPasswords = [:]
    }

    private func performRestore(_ url: URL, keepNames: Bool, archivedAndClosed: ArchivedAndClosedChoice) {
        let passwords = accountPasswords
        clearAccountPasswords()
        do {
            let options = RestoreOptions(
                keepOriginalNames: keepNames,
                restoreSettings: restoreSettings,
                archivedAndClosedItems: archivedAndClosed,
                newAccountPasswords: passwords
            )
            let report = try BackupService.restore(from: url, options: options, context: modelContext)
            message = report.summary
        } catch {
            message = "Restore failed: \(error.localizedDescription)"
        }
        refresh()
    }

    private func saveChanges() {
        do {
            try modelContext.save()
        } catch {
            message = "Could not save the change: \(error.localizedDescription)"
        }
    }

    private func deleteProject() {
        guard let project else { return }
        do {
            try AdminService.delete(project, context: modelContext)
            message = "Deleted \(project.name)."
            onDeleted()
        } catch {
            message = "Delete failed: \(error.localizedDescription)"
        }
    }

    /// Deletes archived items past their retention date. Runs each time the panel opens.
    private func purgeExpiredArchives() {
        do {
            let deleted = try ArchiveRetentionService.purgeExpired(context: modelContext, actor: "System")
            if deleted > 0 {
                message = "Deleted \(deleted) expired archived items. This cannot be undone."
            }
        } catch {
            message = "Retention cleanup failed: \(error.localizedDescription)"
        }
    }

    private func refresh() {
        backups = BackupService.restorableBackupFiles()
        crashReports = AdminService.systemCrashReports()
    }
}
