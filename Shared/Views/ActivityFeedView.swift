import SwiftUI
import SwiftData

/// iPhone: the project's recent activity, newest first. Read-only. Heartbeat entries are hidden by default.
struct ActivityFeedView: View {
    @Query(sort: \AppUser.username) private var users: [AppUser]
    @State private var hideHeartbeats = true
    let project: Project

    var body: some View {
        let logs = project.items.flatMap(\.activityLogs)
        let entries = ActivityFeedRules.entries(from: logs, hideHeartbeats: hideHeartbeats)
        Group {
            if entries.isEmpty {
                ContentUnavailableView(
                    "No activity yet",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Changes to work items appear here.")
                )
            } else {
                List {
                    ForEach(entries) { entry in
                        if let item = entry.item {
                            NavigationLink {
                                WorkItemDetailView(item: item)
                            } label: {
                                ActivityRow(entry: entry, isAgent: ActivityFeedRules.isAgent(entry.author, users: users))
                            }
                            .listRowBackground(Color.clear)
                        } else {
                            ActivityRow(entry: entry, isAgent: ActivityFeedRules.isAgent(entry.author, users: users))
                                .listRowBackground(Color.clear)
                        }
                    }
                }
            }
        }
        .groupedListStyle()
        .scrollContentBackground(.hidden)
        .background(Appearance.background.ignoresSafeArea())
        .preferredColorScheme(Appearance.colorScheme)
        .navigationTitle("Activity")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Toggle("Hide heartbeats", isOn: $hideHeartbeats)
            }
        }
    }
}

private struct ActivityRow: View {
    let entry: ActivityLog
    let isAgent: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(entry.author.isEmpty ? "Unknown" : entry.author).font(.subheadline.bold())
                if isAgent {
                    Label("AI agent", systemImage: "cpu").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(RelativeDateTimeFormatter().localizedString(for: entry.timestamp, relativeTo: .now))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(entry.field).font(.caption).foregroundStyle(.secondary)
            if !entry.oldValue.isEmpty || !entry.newValue.isEmpty {
                Text("\(entry.oldValue.isEmpty ? "(none)" : entry.oldValue) to \(entry.newValue.isEmpty ? "(none)" : entry.newValue)")
                    .font(.callout)
                    .lineLimit(3)
            }
            if let item = entry.item {
                Text(item.itemKey).font(.caption.monospaced()).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
