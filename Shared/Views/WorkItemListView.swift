import SwiftUI
import SwiftData
#if os(iOS)
import UIKit
#endif

/// Search in the navigation bar on iPad and Mac. The iPhone draws its own search field in PhoneBacklogBar.
private struct DesktopSearch: ViewModifier {
    @Binding var text: String

    func body(content: Content) -> some View {
        if isPhoneIdiom {
            content
        } else {
            content.searchable(text: $text, prompt: "Search key, summary, or labels")
        }
    }
}

@MainActor private var isPhoneIdiom: Bool {
    #if os(iOS)
    UIDevice.current.userInterfaceIdiom == .phone
    #else
    false
    #endif
}

/// iPhone Backlog top row: project bubble, new-item bubble, and a search field, on one line.
private struct PhoneBacklogBar: View {
    @Binding var searchText: String
    @Binding var createType: WorkItemType?

    var body: some View {
        HStack(spacing: 10) {
            Button {
                NotificationCenter.default.post(name: .kyjueShowProjectPicker, object: nil)
            } label: {
                bubble(systemImage: "square.stack.3d.up")
            }
            .accessibilityLabel("Switch project")

            Menu {
                ForEach(WorkItemType.allCases) { type in
                    Button(type.description, systemImage: type.symbolName) { createType = type }
                }
            } label: {
                bubble(systemImage: "plus")
            }
            .accessibilityLabel("New work item")

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Appearance.text.opacity(0.7))
                TextField("Search", text: $searchText)
                    .foregroundStyle(Appearance.text)
                    .submitLabel(.search)
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(Capsule().fill(Appearance.surface))
            .overlay(Capsule().stroke(Appearance.fill, lineWidth: 1))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Appearance.background)
    }

    private func bubble(systemImage: String) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Appearance.text)
            .frame(width: 40, height: 40)
            .background(Circle().fill(Appearance.surface))
            .overlay(Circle().stroke(Appearance.fill, lineWidth: 1))
    }
}

struct WorkItemListView: View {
    @Environment(\.modelContext) private var modelContext
    let project: Project
    private var isPhone: Bool { isPhoneIdiom }

    @State private var searchText = ""
    @State private var typeFilter: WorkItemType?
    @State private var priorityFilter: WorkItemPriority?
    @State private var statusFilter: WorkItemStatus?
    @State private var createType: WorkItemType?
    @State private var sort: BacklogSort = .id

    private var sortedItems: [WorkItem] {
        switch sort {
        case .id:
            project.items.sorted { $0.numericId < $1.numericId }
        case .priority:
            project.items.sorted {
                let a = WorkItemPriority.allCases.firstIndex(of: $0.priority) ?? 0
                let b = WorkItemPriority.allCases.firstIndex(of: $1.priority) ?? 0
                return a == b ? $0.numericId < $1.numericId : a < b
            }
        case .type:
            project.items.sorted {
                let a = WorkItemType.allCases.firstIndex(of: $0.type) ?? 0
                let b = WorkItemType.allCases.firstIndex(of: $1.type) ?? 0
                return a == b ? $0.numericId < $1.numericId : a < b
            }
        case .newest:
            project.items.sorted { $0.createdAt > $1.createdAt }
        }
    }

    private var filteredItems: [WorkItem] {
        sortedItems.filter { matchesFilters($0) && matchesSearch($0) }
    }

    /// Filtered items in sections: "No sprint" first, then each sprint in date order.
    private var groups: [BacklogGroup] {
        let items = filteredItems
        let sprints = project.sprints.sorted { $0.startDate < $1.startDate }
        let sprintIDs = Set(sprints.map(\.id))
        var result: [BacklogGroup] = []
        let loose = items.filter { item in item.sprint.map { !sprintIDs.contains($0.id) } ?? true }
        if !loose.isEmpty {
            result.append(BacklogGroup(id: "none", title: "No sprint", items: loose))
        }
        for sprint in sprints {
            let inSprint = items.filter { $0.sprint?.id == sprint.id }
            if !inSprint.isEmpty {
                result.append(BacklogGroup(id: sprint.id.uuidString, title: sprint.name, items: inSprint))
            }
        }
        return result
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
                if isPhone {
                    // The iPhone top row has no room for Sort, so it sits in the list.
                    Picker("Sort", selection: $sort) {
                        ForEach(BacklogSort.allCases) { Text($0.title).tag($0) }
                    }
                    .listRowBackground(Color.clear)
                }
            }

            Section {
                BacklogColumnHeader()
            }
            .listRowBackground(Color.clear)

            ForEach(groups) { group in
                Section {
                    ForEach(group.items) { item in
                        NavigationLink {
                            WorkItemDetailView(item: item)
                        } label: {
                            WorkItemRow(item: item)
                        }
                        // Rows sit on the theme background, as on the Mac (no system gray row fill).
                        .listRowBackground(Color.clear)
                        // Visible on iPhone: swipe right to plan the item into the active sprint.
                        .swipeActions(edge: .leading) {
                            if let target = BacklogSprintRules.targetSprint(for: item, active: SprintService.activeSprint(in: project)) {
                                Button("To Sprint") {
                                    SprintService.assign(item, to: target, context: modelContext)
                                }
                                .tint(.purple)
                            }
                        }
                        .contextMenu {
                            if let active = SprintService.activeSprint(in: project), item.sprint?.id != active.id {
                                Button("Add to \(active.name)") {
                                    SprintService.assign(item, to: active, context: modelContext)
                                }
                            }
                            if item.sprint != nil {
                                Button("Remove from Sprint") {
                                    SprintService.assign(item, to: nil, context: modelContext)
                                }
                            }
                        }
                    }
                    .onDelete { delete(group.items, at: $0) }
                } header: {
                    HStack {
                        Text(group.title)
                        Text("\(group.items.count)").foregroundStyle(.secondary)
                    }
                    .font(Appearance.base(.caption).weight(.semibold))
                }
            }
        }
        .groupedListStyle()
        .scrollContentBackground(.hidden)
        .background(Color.appGroupedBackground)
        .modifier(DesktopSearch(text: $searchText))
        .safeAreaInset(edge: .top, spacing: 0) {
            if isPhone {
                PhoneBacklogBar(searchText: $searchText, createType: $createType)
            }
        }
        #if os(iOS)
        .toolbar(isPhone ? .hidden : .visible, for: .navigationBar)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Picker("Sort", selection: $sort) {
                    ForEach(BacklogSort.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                .help("Sort the backlog")
            }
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
            // On the iPhone the three filter buttons sit in the middle of the row.
            .frame(maxWidth: isPhone ? .infinity : nil)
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
        .background(Capsule().fill(active ? KyjuePalette.blue.opacity(0.18) : Color.appFill))
        .foregroundStyle(active ? KyjuePalette.blue : Color.primary)
    }

    private func delete(_ items: [WorkItem], at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(items[index])
        }
    }
}

/// How the Backlog orders its items. ID is the default.
enum BacklogSort: String, CaseIterable, Identifiable {
    case id, priority, type, newest

    var id: String { rawValue }

    var title: String {
        switch self {
        case .id: "Sort by ID"
        case .priority: "Sort by Priority"
        case .type: "Sort by Type"
        case .newest: "Newest First"
        }
    }
}

/// One section of the Backlog: a sprint, or the items with no sprint.
struct BacklogGroup: Identifiable {
    let id: String
    let title: String
    let items: [WorkItem]
}
