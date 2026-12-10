import SwiftUI
import SwiftData

@main
struct KyjueMacApp: App {
    private let container: ModelContainer

    @MainActor
    init() {
        do {
            container = try KyjueSchema.makeContainer()
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
        PreviewSampleData.seedIfNeeded(in: container.mainContext)
        #if DEBUG
        if UITestMode.isEnabled { UITestMode.seedAdministrator(in: container.mainContext) }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .themed()
                .onAppear { UITestHooks.applyWindowSize() }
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
