import SwiftUI
import SwiftData

struct EpicsView: View {
    @Environment(\.modelContext) private var modelContext
    let project: Project

    @State private var showingCreate = false

    private var epics: [WorkItem] {
        project.items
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
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                            StatusBadge(status: epic.status)
                        }
                        Text(epic.summary)
                            .font(.headline)
                        ChildProgressBar(done: epic.childProgress.done, total: epic.childProgress.total)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Epics")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("New Epic", systemImage: "plus") { showingCreate = true }
            }
        }
        .sheet(isPresented: $showingCreate) {
            CreateWorkItemSheet(project: project, defaultType: .epic)
        }
    }
}
