import SwiftUI
import SwiftData

@main
struct KyjuePhoneApp: App {
    private let container: ModelContainer

    @MainActor
    init() {
        do {
            container = try KyjueSchema.makeContainer()
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
        PreviewSampleData.seedIfNeeded(in: container.mainContext, name: "Kyjue iPhone")
        BlockedItemsBridge.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            PhoneRoot()
        }
        .modelContainer(container)
    }
}

/// Shows the phone's navigation and sends the blocked items to the Watch whenever they change.
private struct PhoneRoot: View {
    @Query(sort: \Project.name) private var projects: [Project]
    @Environment(\.modelContext) private var modelContext

    private var blocked: [BlockedItemSnapshot] {
        projects.flatMap { BlockedSnapshotCoding.snapshot(of: WorkItem.visible($0.items)) }
    }

    var body: some View {
        MainNavigationView()
            // kyjue:// links from agents, for example a heartbeat check-in.
            .onOpenURL { KyjueURLHandler.handle($0, context: modelContext) }
            // The theme background and color scheme cover the whole window in every orientation.
            // Without this, a rotated window showed white.
            .background(Appearance.background.ignoresSafeArea())
            .preferredColorScheme(Appearance.colorScheme)
            .onAppear { BlockedItemsBridge.shared.publish(blocked) }
            .onChange(of: blocked) { _, newValue in BlockedItemsBridge.shared.publish(newValue) }
    }
}
