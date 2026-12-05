import SwiftUI
import SwiftData

/// The Administrator window. Opened from Settings → Administrator. It is a normal window,
/// so it can be moved, tiled, or snapped beside the main window like any other.
struct AdministratorWindow: View {
    static let id = "administrator"

    @Query(sort: \Project.name) private var projects: [Project]
    @AppStorage("kyjue.selectedProjectID") private var selectedProjectID = ""

    private var isAdministrator: Bool {
        AuthSession.shared.current?.role == .administrator
    }

    private var selectedProject: Project? {
        projects.first { $0.id.uuidString == selectedProjectID } ?? projects.first
    }

    var body: some View {
        if isAdministrator {
            AdminPanelView(project: selectedProject) {
                // The deleted project is gone; the main window falls back to the first remaining project.
                selectedProjectID = ""
            }
        } else {
            ContentUnavailableView("Administrators Only", systemImage: "lock", description: Text("Sign in as an administrator to use this panel."))
                .frame(minWidth: 420, minHeight: 300)
        }
    }
}
