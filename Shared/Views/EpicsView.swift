import SwiftUI
import SwiftData

struct EpicsView: View {
    @Environment(\.modelContext) private var modelContext
    let project: Project

    @State private var showingCreate = false

    private var epics: [WorkItem] {
        WorkItem.visible(project.items)
            .filter { $0.type == .epic }
            .sorted { $0.numericId < $1.numericId }
    }

    var body: some View {
        List {
            if epics.isEmpty {
                ContentUnavailableView("No Epics", systemImage: "bolt", description: Text("Create an epic to group related work."))
            }
            ForEach(epics) { epic in
                NavigationLink {
                    WorkItemDetailView(item: epic)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(epic.itemKey)
                                .font(Appearance.base(.caption).monospaced())
                                .foregroundStyle(.secondary)
                            StatusBadge(status: epic.status)
                        }
                        Text(epic.summary)
                            .font(Appearance.base(.headline).bold())
                        ChildProgressBar(done: epic.childProgress.done, total: epic.childProgress.total)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .groupedListStyle()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Epic", systemImage: "plus") { showingCreate = true }
            }
        }
        .sheet(isPresented: $showingCreate) {
            CreateWorkItemSheet(project: project, defaultType: .epic)
        }
    }
}
