import SwiftUI
import SwiftData

struct WorkItemListView: View {
    @Environment(\.modelContext) private var modelContext
    let project: Project

    @State private var searchText = ""
    @State private var typeFilter: WorkItemType?
    @State private var priorityFilter: WorkItemPriority?
    @State private var statusFilter: WorkItemStatus?
    @State private var createType: WorkItemType?

    private var sortedItems: [WorkItem] {
        project.items.sorted { $0.numericId < $1.numericId }
    }

    private var filteredItems: [WorkItem] {
        sortedItems.filter { matchesFilters($0) && matchesSearch($0) }
    }

    private var hasActiveFilters: Bool {
        typeFilter != nil || priorityFilter != nil || statusFilter != nil
    }

    private func matchesFilters(_ item: WorkItem) -> Bool {
        if let typeFilter, item.type != typeFilter { return false }
        if let priorityFilter, item.priority != priorityFilter { return false }
        if let statusFilter, item.status != statusFilter { return false }
        return true
    }

    private func matchesSearch(_ item: WorkItem) -> Bool {
        let query = searchText.trimmed
        guard !query.isEmpty else { return true }
        return item.itemKey.localizedCaseInsensitiveContains(query)
            || item.summary.localizedCaseInsensitiveContains(query)
            || item.labels.contains { $0.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        List {
            Section {
                filterPills
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
            }

            Section {
                ForEach(filteredItems) { item in
                    NavigationLink {
                        WorkItemDetailView(item: item)
                    } label: {
                        WorkItemRow(item: item)
                    }
                }
                .onDelete(perform: delete)
            }
        }
        .groupedListStyle()
        .searchable(text: $searchText, prompt: "Search key, summary, or labels")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    ForEach(WorkItemType.allCases) { type in
                        Button(type.description, systemImage: type.symbolName) { createType = type }
                    }
                } label: {
                    Label("New", systemImage: "plus")
                }
                .help("Create a work item of any type")
            }
        }
        .sheet(item: $createType) { type in
            CreateWorkItemSheet(project: project, defaultType: type)
        }
        .overlay {
            if filteredItems.isEmpty {
                if searchText.isEmpty && !hasActiveFilters {
                    ContentUnavailableView("No Work Items", systemImage: "tray", description: Text("Choose New to create the first one."))
                } else {
                    ContentUnavailableView.search(text: searchText)
                }
            }
        }
    }

    private var filterPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    Picker("Type", selection: $typeFilter) {
                        Text("Any").tag(nil as WorkItemType?)
                        ForEach(WorkItemType.allCases) { Text($0.description).tag(Optional($0)) }
                    }
                } label: {
                    pill("Type", value: typeFilter?.description, active: typeFilter != nil)
                }

                Menu {
                    Picker("Priority", selection: $priorityFilter) {
                        Text("Any").tag(nil as WorkItemPriority?)
                        ForEach(WorkItemPriority.allCases) { Text($0.description).tag(Optional($0)) }
                    }
                } label: {
                    pill("Priority", value: priorityFilter?.description, active: priorityFilter != nil)
                }

                Menu {
                    Picker("Status", selection: $statusFilter) {
                        Text("Any").tag(nil as WorkItemStatus?)
                        ForEach(WorkItemStatus.allCases) { Text($0.description).tag(Optional($0)) }
                    }
                } label: {
                    pill("Status", value: statusFilter?.description, active: statusFilter != nil)
                }

                if hasActiveFilters {
                    Button("Clear") {
                        typeFilter = nil
                        priorityFilter = nil
                        statusFilter = nil
                    }
                    .font(Appearance.base(.subheadline).weight(.semibold))
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private func pill(_ title: String, value: String?, active: Bool) -> some View {
        HStack(spacing: 4) {
            Text(value ?? title)
            Image(systemName: "chevron.down").font(Appearance.base(.caption2))
        }
        .font(Appearance.base(.subheadline))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Capsule().fill(active ? Appearance.accent.opacity(0.2) : Color.appFill))
        .foregroundStyle(active ? Appearance.accent : Color.primary)
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(filteredItems[index])
        }
    }
}
