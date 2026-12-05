import SwiftUI
import SwiftData

@main
struct KyjuePhoneApp: App {
    private let container: ModelContainer

    @MainActor
    init() {
        do {
            container = try ModelContainer(for: Project.self, WorkItem.self, ItemComment.self, ActivityLog.self, WorkItemLink.self, Sprint.self)
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
        PreviewSampleData.seedIfNeeded(in: container.mainContext)
    }

    var body: some Scene {
        WindowGroup {
            MainNavigationView()
        }
        .modelContainer(container)
    }
}
