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
    @State private var pendingDelete: [WorkItem] = []
    @State private var confirmingDelete = false
    @State private var confirmingPermanentDelete = false

    /// Items that are not archived. Every list, count, and picker here reads this, never `project.items`.
    private var visibleItems: [WorkItem] {
        WorkItem.visible(project.items)
    }

    private var sortedItems: [WorkItem] {
        switch sort {
        case .id:
            visibleItems.sorted { $0.numericId < $1.numericId }
        case .priority:
            visibleItems.sorted {
                let a = WorkItemPriority.allCases.firstIndex(of: $0.priority) ?? 0
                let b = WorkItemPriority.allCases.firstIndex(of: $1.priority) ?? 0
                return a == b ? $0.numericId < $1.numericId : a < b
            }
        case .severity:
            // Critical first, then High, Medium, Low; items with no severity go last.
            visibleItems.sorted {
                switch ($0.severity, $1.severity) {
                case let (a?, b?):
                    let ia = BugSeverity.allCases.firstIndex(of: a) ?? 0
                    let ib = BugSeverity.allCases.firstIndex(of: b) ?? 0
                    return ia == ib ? $0.numericId < $1.numericId : ia < ib
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): return $0.numericId < $1.numericId
                }
            }
        case .type:
            visibleItems.sorted {
                let a = WorkItemType.allCases.firstIndex(of: $0.type) ?? 0
                let b = WorkItemType.allCases.firstIndex(of: $1.type) ?? 0
                return a == b ? $0.numericId < $1.numericId : a < b
            }
        case .newest:
            visibleItems.sorted { $0.createdAt > $1.createdAt }
        case .updated:
            visibleItems.sorted { $0.updatedAt > $1.updatedAt }
        case .title:
            visibleItems.sorted { $0.summary.localizedCaseInsensitiveCompare($1.summary) == .orderedAscending }
        case .assignee:
            visibleItems.sorted {
                let a = $0.assignee.isEmpty ? "\u{FFFF}" : $0.assignee
                let b = $1.assignee.isEmpty ? "\u{FFFF}" : $1.assignee
                return a == b ? $0.numericId < $1.numericId : a.localizedCaseInsensitiveCompare(b) == .orderedAscending
            }
        case .dueDate:
            visibleItems.sorted {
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

    /// Filtered items in sections: "Backlog" (items with no sprint) first, then each sprint in date order.
    private var groups: [BacklogGroup] {
        let items = filteredItems
        let sprints = project.sprints.sorted { $0.startDate < $1.startDate }
        let sprintIDs = Set(sprints.map(\.id))
        var result: [BacklogGroup] = []
        let loose = items.filter { item in item.sprint.map { !sprintIDs.contains($0.id) } ?? true }
        if !loose.isEmpty {
            result.append(BacklogGroup(id: "none", title: "Backlog", items: loose))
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
        Set(visibleItems.map(\.assignee).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }).sorted()
    }

    private var labelNames: [String] {
        Set(visibleItems.flatMap(\.labels)).sorted()
    }

    private var sprintsByDate: [Sprint] {
        project.sprints.sorted { $0.startDate < $1.startDate }
    }

    private var epics: [WorkItem] {
        visibleItems.filter { $0.type == .epic }.sorted { $0.numericId < $1.numericId }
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
                    .onDelete { requestDelete(group.items, at: $0) }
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
        .alert(deleteTitle, isPresented: $confirmingDelete) {
            // Default: the delete is recorded in Change History and can be undone.
            Button("Delete", role: .destructive) { deletePending() }
            Button("Delete Permanently…", role: .destructive) {
                // Second warning opens after this alert closes.
                Task { @MainActor in confirmingPermanentDelete = true }
            }
            Button("Cancel", role: .cancel) { pendingDelete = [] }
        } message: {
            Text(deleteMessage(permanent: false))
        }
        .alert(permanentDeleteTitle, isPresented: $confirmingPermanentDelete) {
            Button("Delete Permanently", role: .destructive) { deletePermanently() }
            Button("Cancel", role: .cancel) { pendingDelete = [] }
        } message: {
            Text(deleteMessage(permanent: true))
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
                    Picker("Severity", selection: $filter.severity) {
                        Text("Any").tag(nil as BugSeverity?)
                        ForEach(BugSeverity.allCases) { Text($0.description).tag(Optional($0)) }
                    }
                } label: {
                    pill("Severity", value: filter.severity?.description, active: filter.severity != nil)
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
                        Text("Backlog").tag(BacklogChoice<UUID>.none)
                        ForEach(sprintsByDate) { Text($0.name).tag(BacklogChoice<UUID>.value($0.id)) }
                    }
                } label: {
                    pill("Sprint", value: choiceTitle(filter.sprint, none: "Backlog") { id in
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

    /// Swipe delete asks first. The rows stay until the person confirms.
    private func requestDelete(_ items: [WorkItem], at offsets: IndexSet) {
        pendingDelete = offsets.map { items[$0] }
        confirmingDelete = !pendingDelete.isEmpty
    }

    /// Default delete. Takes a snapshot first, so Undo in Change History can rebuild the items with their children,
    /// comments, activity, links, work logs and custom field values.
    private func deletePending() {
        let roots = pendingRoots
        guard !roots.isEmpty else {
            pendingDelete = []
            return
        }
        let snapshot = WorkItemSnapshot.capture(roots)
        ChangeHistory.shared.record(
            deleteSummary(roots, permanent: false),
            actor: currentActor,
            steps: [.workItemSnapshot(snapshot)]
        )
        for item in pendingDelete {
            modelContext.delete(item)
        }
        pendingDelete = []
    }

    /// Permanent delete, behind its own warning. No snapshot is taken, so it cannot be undone.
    /// Change History records that it happened.
    private func deletePermanently() {
        let roots = pendingRoots
        ChangeHistory.shared.recordPermanent(
            deleteSummary(roots, permanent: true),
            actor: currentActor
        )
        for item in pendingDelete {
            modelContext.delete(item)
        }
        pendingDelete = []
    }

    /// The chosen items that are not inside another chosen item. A child of a chosen item is captured through its parent.
    private var pendingRoots: [WorkItem] {
        let chosen = Set(pendingDelete.map(\.id))
        return pendingDelete.filter { item in
            var ancestor = item.parent
            while let current = ancestor {
                if chosen.contains(current.id) { return false }
                ancestor = current.parent
            }
            return true
        }
    }

    private var currentActor: String {
        AuthSession.shared.current?.username ?? "Unknown"
    }

    private func deleteSummary(_ roots: [WorkItem], permanent: Bool) -> String {
        let verb = permanent ? "Permanently deleted" : "Deleted"
        if roots.count == 1, let only = roots.first {
            return "\(verb) \(only.itemKey) \(only.summary)"
        }
        return "\(verb) \(roots.count) work items"
    }

    private var deleteTitle: String {
        pendingDelete.count == 1 ? "Delete \(pendingDelete[0].itemKey)?" : "Delete \(pendingDelete.count) work items?"
    }

    private var permanentDeleteTitle: String {
        pendingDelete.count == 1
            ? "Delete \(pendingDelete[0].itemKey) permanently?"
            : "Delete \(pendingDelete.count) work items permanently?"
    }

    /// Names the item (or items) and counts what is removed with them: child items (recursively), comments,
    /// activity entries, links, and work log entries. Counts come from the model relationships.
    private func deleteMessage(permanent: Bool) -> String {
        var removed: [WorkItem] = []
        var seen = Set<UUID>()
        func collect(_ item: WorkItem) {
            guard seen.insert(item.id).inserted else { return }
            removed.append(item)
            item.children.forEach(collect)
        }
        pendingDelete.forEach(collect)

        let childCount = removed.count - pendingDelete.count
        let commentCount = removed.reduce(0) { $0 + $1.comments.count }
        let activityCount = removed.reduce(0) { $0 + $1.activityLogs.count }
        let linkCount = Set(removed.flatMap { $0.outgoingLinks + $0.incomingLinks }.map(\.id)).count
        let workLogCount = removed.reduce(0) { $0 + $1.workLogs.count }

        let lead: String
        if let only = pendingDelete.first, pendingDelete.count == 1 {
            lead = "\(only.itemKey) \(only.summary) will be deleted."
        } else {
            lead = "\(pendingDelete.count) work items will be deleted."
        }
        let counts = [
            countText(childCount, "child item", "child items"),
            countText(commentCount, "comment", "comments"),
            countText(activityCount, "activity entry", "activity entries"),
            countText(linkCount, "link", "links"),
            countText(workLogCount, "work log entry", "work log entries"),
        ]
        let removedText = "Deleting them also deletes \(counts.joined(separator: ", "))."
        if permanent {
            return "\(lead) \(removedText) This cannot be undone. Change History records that it happened, but it cannot restore the items."
        }
        return "\(lead) \(removedText) You can undo this from Change History."
    }

    private func countText(_ count: Int, _ singular: String, _ plural: String) -> String {
        "\(count) \(count == 1 ? singular : plural)"
    }
}

/// How the Backlog orders its items. ID is the default.
enum BacklogSort: String, CaseIterable, Identifiable {
    case id, priority, severity, type, newest, updated, title, assignee, dueDate

    var id: String { rawValue }

    var title: String {
        switch self {
        case .id: "Sort by ID"
        case .priority: "Sort by Priority"
        case .severity: "Sort by Severity"
        case .type: "Sort by Type"
        case .newest: "Newest First"
        case .updated: "Recently Updated"
        case .title: "Sort by Title (A to Z)"
        case .assignee: "Sort by Assignee"
        case .dueDate: "Sort by Due Date"
        }
    }
}

/// One section of the Backlog: a sprint, or the items with no sprint (labelled "Backlog").
struct BacklogGroup: Identifiable {
    let id: String
    let title: String
    let items: [WorkItem]
}
