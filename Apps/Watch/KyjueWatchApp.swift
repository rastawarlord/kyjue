import SwiftUI
import SwiftData

@main
struct KyjueWatchApp: App {
    private let container: ModelContainer

    @MainActor
    init() {
        do {
            container = try KyjueSchema.makeContainer()
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
        PreviewSampleData.seedIfNeeded(in: container.mainContext, name: "Kyjue Watch")
    }

    var body: some Scene {
        WindowGroup {
            WatchRootView()
        }
        .modelContainer(container)
    }
}
