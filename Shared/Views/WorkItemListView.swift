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
    @State private var filter = BacklogFilter()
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
        case .updated:
            project.items.sorted { $0.updatedAt > $1.updatedAt }
        case .title:
            project.items.sorted { $0.summary.localizedCaseInsensitiveCompare($1.summary) == .orderedAscending }
        case .assignee:
            project.items.sorted {
                let a = $0.assignee.isEmpty ? "\u{FFFF}" : $0.assignee
                let b = $1.assignee.isEmpty ? "\u{FFFF}" : $1.assignee
                return a == b ? $0.numericId < $1.numericId : a.localizedCaseInsensitiveCompare(b) == .orderedAscending
            }
        case .dueDate:
            project.items.sorted {
                switch ($0.dueDate, $1.dueDate) {
                case let (a?, b?): return a == b ? $0.numericId < $1.numericId : a < b
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): return $0.numericId < $1.numericId
                }
            }
        }
    }

    private var filteredItems: [WorkItem] {
        sortedItems.filter { filter.matches($0) && matchesSearch($0) }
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

    private var hasActiveFilters: Bool { filter.isActive }

    /// Choices for the filter menus, built from what is in this project.
    private var assigneeNames: [String] {
        Set(project.items.map(\.assignee).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }).sorted()
    }

    private var labelNames: [String] {
        Set(project.items.flatMap(\.labels)).sorted()
    }

    private var sprintsByDate: [Sprint] {
        project.sprints.sorted { $0.startDate < $1.startDate }
    }

    private var epics: [WorkItem] {
        project.items.filter { $0.type == .epic }.sorted { $0.numericId < $1.numericId }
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
                    Picker("Type", selection: $filter.type) {
                        Text("Any").tag(nil as WorkItemType?)
                        ForEach(WorkItemType.allCases) { Text($0.description).tag(Optional($0)) }
                    }
                } label: {
                    pill("Type", value: filter.type?.description, active: filter.type != nil)
                }

                Menu {
                    Picker("Priority", selection: $filter.priority) {
                        Text("Any").tag(nil as WorkItemPriority?)
                        ForEach(WorkItemPriority.allCases) { Text($0.description).tag(Optional($0)) }
                    }
                } label: {
                    pill("Priority", value: filter.priority?.description, active: filter.priority != nil)
                }

                Menu {
                    Picker("Status", selection: $filter.status) {
                        Text("Any").tag(nil as WorkItemStatus?)
                        ForEach(WorkItemStatus.allCases) { Text($0.description).tag(Optional($0)) }
                    }
                } label: {
                    pill("Status", value: filter.status?.description, active: filter.status != nil)
                }

                Menu {
                    Picker("Assignee", selection: $filter.assignee) {
                        Text("Anyone").tag(BacklogChoice<String>.any)
                        Text("Unassigned").tag(BacklogChoice<String>.none)
                        ForEach(assigneeNames, id: \.self) { Text($0).tag(BacklogChoice<String>.value($0)) }
                    }
                } label: {
                    pill("Assignee", value: choiceTitle(filter.assignee, none: "Unassigned", value: { $0 }),
                         active: filter.assignee != .any)
                }

                Menu {
                    Picker("Sprint", selection: $filter.sprint) {
                        Text("Any sprint").tag(BacklogChoice<UUID>.any)
                        Text("No sprint").tag(BacklogChoice<UUID>.none)
                        ForEach(sprintsByDate) { Text($0.name).tag(BacklogChoice<UUID>.value($0.id)) }
                    }
                } label: {
                    pill("Sprint", value: choiceTitle(filter.sprint, none: "No sprint") { id in
                        sprintsByDate.first { $0.id == id }?.name ?? "Sprint"
                    }, active: filter.sprint != .any)
                }

                Menu {
                    Picker("Epic", selection: $filter.epic) {
                        Text("Any epic").tag(BacklogChoice<UUID>.any)
                        Text("No epic").tag(BacklogChoice<UUID>.none)
                        ForEach(epics) { Text("\($0.itemKey) \($0.summary)").tag(BacklogChoice<UUID>.value($0.id)) }
                    }
                } label: {
                    pill("Epic", value: choiceTitle(filter.epic, none: "No epic") { id in
                        epics.first { $0.id == id }?.itemKey ?? "Epic"
                    }, active: filter.epic != .any)
                }

                Menu {
                    Picker("Label", selection: $filter.label) {
                        Text("Any label").tag(BacklogChoice<String>.any)
                        Text("No labels").tag(BacklogChoice<String>.none)
                        ForEach(labelNames, id: \.self) { Text($0).tag(BacklogChoice<String>.value($0)) }
                    }
                } label: {
                    pill("Label", value: choiceTitle(filter.label, none: "No labels", value: { $0 }),
                         active: filter.label != .any)
                }

                Menu {
                    Picker("Due", selection: $filter.due) {
                        Text("Any date").tag(nil as BacklogDueWindow?)
                        ForEach(BacklogDueWindow.allCases) { Text($0.title).tag(Optional($0)) }
                    }
                } label: {
                    pill("Due", value: filter.due?.title, active: filter.due != nil)
                }

                if hasActiveFilters {
                    Button("Clear") { filter = BacklogFilter() }
                        .font(Appearance.base(.subheadline).weight(.semibold))
                        .buttonStyle(.bordered)
                }
            }
            // On the iPhone the filter buttons sit in the middle of the row.
            .frame(maxWidth: isPhone ? .infinity : nil)
        }
    }

    /// The text a filter pill shows: its title when nothing is chosen, otherwise the chosen value.
    private func choiceTitle<Value: Hashable>(_ choice: BacklogChoice<Value>, none: String,
                                              value: (Value) -> String) -> String? {
        switch choice {
        case .any: nil
        case .none: none
        case .value(let v): value(v)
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
    case id, priority, type, newest, updated, title, assignee, dueDate

    var id: String { rawValue }

    var title: String {
        switch self {
        case .id: "Sort by ID"
        case .priority: "Sort by Priority"
        case .type: "Sort by Type"
        case .newest: "Newest First"
        case .updated: "Recently Updated"
        case .title: "Sort by Title (A to Z)"
        case .assignee: "Sort by Assignee"
        case .dueDate: "Sort by Due Date"
        }
    }
}

/// One section of the Backlog: a sprint, or the items with no sprint.
struct BacklogGroup: Identifiable {
    let id: String
    let title: String
    let items: [WorkItem]
}
