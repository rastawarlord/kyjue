import SwiftUI
import SwiftData

/// Compact companion: the first project's open items, with one tap to mark an item done.
struct WatchRootView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Project.name) private var projects: [Project]

    private var openItems: [WorkItem] {
        guard let project = projects.first else { return [] }
        return project.items
            .filter { $0.status != .done }
            .sorted { $0.numericId < $1.numericId }
    }

    var body: some View {
        NavigationStack {
            List {
                if openItems.isEmpty {
                    Text("No open items")
                        .foregroundStyle(.secondary)
                }
                ForEach(openItems) { item in
                    Button {
                        WorkItemService.changeStatus(of: item, to: .done, context: modelContext)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.itemKey)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                            Text(item.summary)
                                .font(.footnote)
                                .lineLimit(2)
                        }
                    }
                }
            }
            .navigationTitle(projects.first?.name ?? "Kyjue")
        }
    }
}
