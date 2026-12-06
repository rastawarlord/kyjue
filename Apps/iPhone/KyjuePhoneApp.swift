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

    private var blocked: [BlockedItemSnapshot] {
        projects.flatMap { BlockedSnapshotCoding.snapshot(of: $0.items) }
    }

    var body: some View {
        MainNavigationView()
            .onAppear { BlockedItemsBridge.shared.publish(blocked) }
            .onChange(of: blocked) { _, newValue in BlockedItemsBridge.shared.publish(newValue) }
    }
}
