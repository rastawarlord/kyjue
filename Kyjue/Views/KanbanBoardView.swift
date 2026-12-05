import SwiftUI
import SwiftData

struct KanbanBoardView: View {
    @Environment(\.modelContext) private var modelContext
    let project: Project

    @State private var showingCreate = false

    private let columns: [WorkItemStatus] = [.todo, .inProgress, .done]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            HStack(alignment: .top, spacing: 16) {
                ForEach(columns) { status in
                    column(for: status)
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Board")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("New Work Item", systemImage: "plus") { showingCreate = true }
            }
        }
        .sheet(isPresented: $showingCreate) {
            CreateWorkItemSheet(project: project)
        }
    }

    private func items(in status: WorkItemStatus) -> [WorkItem] {
        project.items
            .filter { $0.status == status }
            .sorted { $0.numericId < $1.numericId }
    }

    private func column(for status: WorkItemStatus) -> some View {
        let cards = items(in: status)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(status.description)
                    .font(.headline)
                Spacer()
                Text("\(cards.count)")
                    .font(.caption.monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color(.systemGray5)))
            }

            ForEach(cards) { item in
                NavigationLink {
                    WorkItemDetailView(item: item)
                } label: {
                    BoardCard(item: item)
                }
                .buttonStyle(.plain)
                .draggable(item.id.uuidString) {
                    BoardCard(item: item)
                        .frame(width: 260)
                }
            }

            if cards.isEmpty {
                Text("Drop items here")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(width: 290, alignment: .topLeading)
        .frame(minHeight: 240, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(.secondarySystemGroupedBackground))
        )
        .dropDestination(for: String.self) { ids, _ in
            handleDrop(ids, to: status)
        }
    }

    private func handleDrop(_ ids: [String], to status: WorkItemStatus) -> Bool {
        guard
            let raw = ids.first,
            let uuid = UUID(uuidString: raw),
            let item = project.items.first(where: { $0.id == uuid })
        else { return false }

        WorkItemService.changeStatus(of: item, to: status, context: modelContext)
        return true
    }
}
