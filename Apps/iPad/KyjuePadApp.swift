import SwiftUI
import SwiftData

@main
struct KyjuePadApp: App {
    @UIApplicationDelegateAdaptor(KyjueAppDelegate.self) private var appDelegate
    private let container: ModelContainer

    @MainActor
    init() {
        do {
            container = try KyjueSchema.makeContainer()
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
        PreviewSampleData.seedIfNeeded(in: container.mainContext, name: "Kyjue iPad")
        #if DEBUG
        if UITestMode.isEnabled { UITestMode.seedAdministrator(in: container.mainContext) }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .themed()
        }
        .modelContainer(container)
    }
}
