import SwiftUI
import SwiftData

/// iPhone: open work grouped by who owns it. AI agents are marked. Blocked items show in red.
struct AgentBoardView: View {
    @Query(sort: \AppUser.username) private var users: [AppUser]
    let project: Project

    var body: some View {
        let groups = AgentBoardRules.openByAssignee(project.items)
        Group {
            if groups.isEmpty {
                ContentUnavailableView(
                    "No open work",
                    systemImage: "person.2",
                    description: Text("Assign items to an agent or a person and they show up here.")
                )
            } else {
                List {
                    ForEach(groups, id: \.name) { group in
                        Section {
                            ForEach(group.items) { item in
                                NavigationLink {
                                    WorkItemDetailView(item: item)
                                } label: {
                                    AgentItemRow(item: item)
                                }
                                // Rows sit on the theme background, as on the Backlog.
                                .listRowBackground(Color.clear)
                            }
                        } header: {
                            header(for: group.name, count: group.items.count)
                        }
                    }
                }
            }
        }
        .groupedListStyle()
        .scrollContentBackground(.hidden)
        .background(Appearance.background.ignoresSafeArea())
        .preferredColorScheme(Appearance.colorScheme)
        .navigationTitle("Agents")
    }

    private func header(for name: String, count: Int) -> some View {
        HStack {
            Text(name.isEmpty ? "Unassigned" : name)
            if isAgent(name) {
                Label("AI agent", systemImage: "cpu").font(.caption)
            }
            Spacer()
            Text("\(count) open").font(.caption)
        }
    }

    private func isAgent(_ name: String) -> Bool {
        !name.isEmpty && users.contains { $0.role == .agent && ($0.displayName == name || $0.username == name) }
    }
}

private struct AgentItemRow: View {
    let item: WorkItem

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(item.itemKey).font(.caption.monospaced()).foregroundStyle(.secondary)
            Text(item.summary).lineLimit(2)
            Spacer(minLength: 8)
            Text(item.status.description)
                .font(.caption)
                .foregroundStyle(item.status == .blocked ? Color.red : Color.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
