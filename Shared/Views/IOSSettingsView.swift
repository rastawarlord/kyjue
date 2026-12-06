import SwiftUI
import SwiftData

#if os(iOS)
/// Settings for iPad and iPhone. The Mac app uses its own Settings window instead.
struct IOSSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var session = AuthSession.shared
    @Query(sort: \Project.name) private var projects: [Project]
    @AppStorage("kyjue.selectedProjectID") private var selectedProjectID = ""

    private var isAdministrator: Bool {
        session.current?.role == .administrator
    }

    private var selectedProject: Project? {
        projects.first { $0.id.uuidString == selectedProjectID } ?? projects.first
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Rotation", selection: orientationBinding) {
                        ForEach(OrientationLock.allCases) { Text($0.title).tag($0) }
                    }
                } header: {
                    Text("Orientation")
                } footer: {
                    Text("Automatic follows the rotation setting on the device. Portrait or Landscape keeps the app in that orientation. The choice is saved with your account.")
                }

                // Same panel as the Mac's Administrator window, shown only to administrators.
                if isAdministrator {
                    Section {
                        NavigationLink {
                            AdminPanelView(project: selectedProject) {
                                selectedProjectID = ""
                            }
                            .navigationTitle("Administrator")
                        } label: {
                            Label("Administrator", systemImage: "wrench.and.screwdriver")
                        }
                    } footer: {
                        Text("Administrator tools for the project, backups, and crash reports.")
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var orientationBinding: Binding<OrientationLock> {
        Binding(
            get: { OrientationLock(rawValue: session.current?.orientationLock ?? "") ?? .automatic },
            set: { value in
                session.current?.orientationLock = value.rawValue
                OrientationLock.apply(value)
            }
        )
    }
}
#endif
