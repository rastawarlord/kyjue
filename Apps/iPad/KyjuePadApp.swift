import SwiftUI
import SwiftData

@main
struct KyjuePadApp: App {
    @UIApplicationDelegateAdaptor(KyjueAppDelegate.self) private var appDelegate
    private let container: ModelContainer

    @MainActor
    init() {
        do {
            container = try ModelContainer(for: Project.self, WorkItem.self, ItemComment.self, ActivityLog.self, WorkItemLink.self, WorkLogEntry.self, CustomFieldDefinition.self, CustomFieldValue.self, Sprint.self, ProgramIncrement.self, AppUser.self)
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
        PreviewSampleData.seedIfNeeded(in: container.mainContext, name: "Kyjue iPad")
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .themed()
        }
        .modelContainer(container)
    }
}
