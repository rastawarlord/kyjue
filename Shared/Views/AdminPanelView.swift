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
    @State private var confirmingDelete = false

    var body: some View {
        Form {
            if let project {
                projectSection(project)
            } else {
                Section("Project changes") {
                    Text("Create a project to make project changes.").foregroundStyle(.secondary)
                }
            }
            backupsSection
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
        .onAppear(perform: refresh)
        .alert("Delete this project?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) { deleteProject() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes \(project?.name ?? "the project") and all its work items, sprints, and program increments. This cannot be undone. Take a backup first.")
        }
    }

    // MARK: - Project changes

    private func projectSection(_ project: Project) -> some View {
        Section {
            CommittedTextField(title: "Name", value: project.name) { value in
                AdminService.rename(project, to: value)
                saveChanges()
            }
            CommittedTextField(title: "Description", value: project.projectDescription, axis: .vertical, allowEmpty: true) { value in
                AdminService.setDescription(project, to: value)
                saveChanges()
            }
            LabeledContent("Key", value: project.key)
            LabeledContent("Work items", value: "\(project.items.count)")
            Button("Delete Project…", role: .destructive) { confirmingDelete = true }
        } header: {
            Text("Project changes")
        } footer: {
            Text("The key is fixed, so existing item keys stay valid.")
        }
    }

    // MARK: - Backups

    private var backupsSection: some View {
        Section {
            Button("Create Backup", systemImage: "externaldrive.badge.plus") {
                run("Backup") { try AdminService.makeBackup(context: modelContext) }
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
            Text("A backup holds every project, item, sprint, comment, history entry, and account name and role. It never holds passwords.")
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
                run("Crash report bundle") { try AdminService.makeCrashBundle() }
            }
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
            Text("The bundle copies crash files with your home folder shown as “~”. Nothing is sent to GitHub. Review the bundle before you share it.")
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

    private func refresh() {
        backups = AdminService.files(in: .backups)
        crashReports = AdminService.systemCrashReports()
    }
}
