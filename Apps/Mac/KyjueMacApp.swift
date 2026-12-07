import SwiftUI
import SwiftData
import AppKit

@main
struct KyjueMacApp: App {
    private let container: ModelContainer

    @MainActor
    init() {
        DiagnosticsLog.shared.start()
        do {
            container = try ModelContainer(for: Project.self, WorkItem.self, ItemComment.self, ActivityLog.self, WorkItemLink.self, WorkLogEntry.self, CustomFieldDefinition.self, CustomFieldValue.self, Sprint.self, ProgramIncrement.self, AppUser.self)
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
        PreviewSampleData.seedIfNeeded(in: container.mainContext)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .themed()
                .onAppear { UITestHooks.applyWindowSize() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    DiagnosticsLog.shared.recordQuit()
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
