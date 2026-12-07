import SwiftUI
import SwiftData
import AppKit

@main
struct KyjueMacApp: App {
    private let container: ModelContainer

    @MainActor
    init() {
        DiagnosticsLog.shared.start()
        let schema = Schema([Project.self, WorkItem.self, ItemComment.self, ActivityLog.self, WorkItemLink.self, WorkLogEntry.self, CustomFieldDefinition.self, CustomFieldValue.self, Sprint.self, ProgramIncrement.self, AppUser.self])
        #if DEBUG
        // UI tests use a temporary store, so they never touch real data.
        let usesTemporaryStore = UITestMode.isEnabled
        #else
        let usesTemporaryStore = false
        #endif
        do {
            container = try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: usesTemporaryStore))
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
        #if DEBUG
        if usesTemporaryStore {
            UITestMode.seedTestAdministrator(in: container.mainContext)
        }
        #endif
        PreviewSampleData.seedIfNeeded(in: container.mainContext)
        // Automatic backups (AutoBackupService) use the real backup folder, so UI test runs on the temporary store skip them.
        if !usesTemporaryStore {
            AutoBackupService.shared.start(context: container.mainContext)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .themed()
                .onAppear { UITestHooks.applyWindowSize() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    DiagnosticsLog.shared.recordQuit()
                    // One automatic backup at quit. Does nothing unless the scheduler was started.
                    AutoBackupService.shared.backUpAtQuit()
                }
        }
        .defaultSize(width: 1280, height: 860)
        .modelContainer(container)
        .commands { KyjueMacCommands() }

        Settings {
            KyjueMacSettings()
                .themed()
        }
        .modelContainer(container)

        Window("Administrator", id: AdministratorWindow.id) {
            AdministratorWindow()
                .themed()
        }
        .defaultSize(width: 540, height: 760)
        .modelContainer(container)
    }
}
