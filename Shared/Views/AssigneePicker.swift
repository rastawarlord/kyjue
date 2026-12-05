import SwiftUI
import SwiftData

/// Picks who owns a work item: "Unassigned", or any active account, including AI agents.
/// The stored value is the account's username. A value from before this picker existed is kept and shown as-is.
struct AssigneePicker: View {
    let title: String
    @Binding var selection: String
    @Query(sort: \AppUser.username) private var users: [AppUser]

    private var activeUsers: [AppUser] {
        users.filter(\.isActive)
    }

    private var hasUnknownValue: Bool {
        !selection.isEmpty && !activeUsers.contains { $0.username == selection }
    }

    var body: some View {
        Picker(title, selection: $selection) {
            Text("Unassigned").tag("")
            if hasUnknownValue {
                Text(selection).tag(selection)
            }
            ForEach(activeUsers, id: \.username) { user in
                Text("\(user.displayName) · \(user.role.description)").tag(user.username)
            }
        }
    }
}
