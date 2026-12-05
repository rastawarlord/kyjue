import SwiftUI
import SwiftData

/// How the board's swimlanes (horizontal rows) are grouped.
enum SwimlaneGrouping: String, CaseIterable, Identifiable {
    case epic, type, priority, assignee

    var id: String { rawValue }

    var label: String {
        switch self {
        case .epic: "Epic"
        case .type: "Type"
        case .priority: "Priority"
        case .assignee: "Assignee"
        }
    }
}

struct SwimlaneGroup: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let tint: Color
    let items: [WorkItem]
}

struct KanbanBoardView: View {
    @Environment(\.modelContext) private var modelContext
    let project: Project

    /// Shared with the View menu, so menu choices apply here immediately.
    @AppStorage(KyjueSettingsKey.swimlaneGrouping) private var groupingRaw = SwimlaneGrouping.epic.rawValue
    private var grouping: SwimlaneGrouping {
        SwimlaneGrouping(rawValue: groupingRaw) ?? .epic
    }
    private var groupingBinding: Binding<SwimlaneGrouping> {
        Binding(get: { grouping }, set: { groupingRaw = $0.rawValue })
    }
    @State private var onlyMine = false
    @State private var recentOnly = false
    @State private var burndownSprint: Sprint?
    @State private var showingCustomFields = false
    @State private var collapsedLanes: Set<String> = []
    @State private var createType: WorkItemType?
    @State private var blockedMessage: String?
    /// The board's name, editable from the Rename action. Shown as the window title.
    @AppStorage("kyjue.boardTitle") private var boardTitle = "Kanban Board"
    @State private var renaming = false
    @State private var draftTitle = ""
    @State private var targetedCell: String?

    private let columns: [WorkItemStatus] = [.todo, .blocked, .inProgress, .review, .done]
    /// Work-in-progress limits per column. Columns over their limit are flagged.
    private let wipLimits: [WorkItemStatus: Int] = [.inProgress: 3]
    /// Lane titles sit in the lane header row, so the columns start at the left edge.
    private let laneTitleWidth: CGFloat = 0
    /// Column width follows the window width, with a minimum that keeps cards readable.
    @State private var availableWidth: CGFloat = 1280
    @AppStorage(KyjueSettingsKey.boardWidthStyle) private var widthStyleRaw = BoardWidthStyle.fit.rawValue

    private var widthStyle: BoardWidthStyle { BoardWidthStyle(rawValue: widthStyleRaw) ?? .fit }

    /// Recomputed on every render, so a change in Settings → Board takes effect at once.
    private var columnWidth: CGFloat {
        max(widthStyle.minColumnWidth, availableWidth / CGFloat(max(columns.count, 1)))
    }

    // MARK: - Data

    private var visibleItems: [WorkItem] {
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now
        return project.items.filter { item in
            (!onlyMine || item.assignee.trimmed == WorkItemService.currentUser)
                && (!recentOnly || item.updatedAt >= weekAgo)
        }
    }

    private var lanes: [SwimlaneGroup] {
        let items = visibleItems.sorted { $0.numericId < $1.numericId }
        switch grouping {
        case .epic:
            // Each epic gets a lane containing its children; the epic itself sits in its own lane.
            var order: [UUID] = []
            var buckets: [UUID: [WorkItem]] = [:]
            var orphans: [WorkItem] = []
            for item in items {
                let epic = item.type == .epic ? item : item.parent?.type == .epic ? item.parent : nil
                guard let epic else { orphans.append(item); continue }
                if buckets[epic.id] == nil { order.append(epic.id); buckets[epic.id] = [] }
                buckets[epic.id, default: []].append(item)
            }
            var groups: [SwimlaneGroup] = order.compactMap { id in
                guard let epic = items.first(where: { $0.id == id }) else { return nil }
                return SwimlaneGroup(id: id.uuidString, title: "\(epic.itemKey)  \(epic.summary)", symbol: "bolt.fill", tint: KyjuePalette.violet, items: buckets[id] ?? [])
            }
            if !orphans.isEmpty {
                groups.append(SwimlaneGroup(id: "none", title: "No epic", symbol: "tray.fill", tint: KyjuePalette.slate, items: orphans))
            }
            return groups

        case .type:
            return WorkItemType.allCases.compactMap { type in
                let members = items.filter { $0.type == type }
                guard !members.isEmpty else { return nil }
                return SwimlaneGroup(id: type.rawValue, title: type.description, symbol: type.symbolName, tint: KyjuePalette.teal, items: members)
            }

        case .priority:
            return WorkItemPriority.allCases.sorted { $0.rank > $1.rank }.compactMap { priority in
                let members = items.filter { $0.priority == priority }
                guard !members.isEmpty else { return nil }
                return SwimlaneGroup(id: priority.rawValue, title: priority.description, symbol: "arrow.up", tint: KyjuePalette.orange, items: members)
            }

        case .assignee:
            let names = Array(Set(items.map { $0.assignee.trimmed })).sorted()
            return names.map { name in
                let members = items.filter { $0.assignee.trimmed == name }
                let title = name.isEmpty ? "Unassigned" : name
                return SwimlaneGroup(id: "assignee-\(name)", title: title, symbol: "person.fill", tint: KyjuePalette.cyan, items: members)
            }
        }
    }

    private var openCount: Int { project.items.filter { $0.status != .done }.count }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {
            boardHeading
            quickFilters
            Divider()
            GeometryReader { viewport in
            ScrollView([.horizontal, .vertical]) {
                VStack(alignment: .leading, spacing: 0) {
                    columnHeaderRow
                    ForEach(lanes) { lane in
                        laneRow(lane)
                        Divider()
                    }
                    if lanes.isEmpty {
                        ContentUnavailableView("No work items", systemImage: "tray", description: Text("Create an item with the + button, or change the filters."))
                            .frame(width: laneTitleWidth + columnWidth * CGFloat(columns.count))
                            .padding(.top, 60)
                    }
                }
                .frame(minWidth: viewport.size.width, minHeight: viewport.size.height, alignment: .topLeading)
                .padding(.bottom, 24)
            }
            .background(Color.appGroupedBackground)
            .accessibilityIdentifier("board-scroll")
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { width in
                availableWidth = width
            })
            }
        }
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
            ToolbarItem(placement: .primaryAction) {
                Button("Rename Board", systemImage: "pencil") {
                    draftTitle = boardTitle
                    renaming = true
                }
            }
        }
        .alert("Rename Board", isPresented: $renaming) {
            TextField("Board name", text: $draftTitle)
            Button("Save") {
                let name = draftTitle.trimmed
                boardTitle = name.isEmpty ? "Kanban Board" : name
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Choose a name for this board.")
        }
        .sheet(item: $createType) { type in
            CreateWorkItemSheet(project: project, defaultType: type)
        }
        .alert("Can't move to Done", isPresented: Binding(
            get: { blockedMessage != nil },
            set: { if !$0 { blockedMessage = nil } }
        )) {
            Button("OK") { blockedMessage = nil }
        } message: {
            Text(blockedMessage ?? "")
        }
    }

    // MARK: - Heading and filters

    private var boardHeading: some View {
        VStack(spacing: 0) {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(project.name) · \(project.items.count) work items · \(openCount) open")
                    .font(Appearance.base(.callout))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Picker("Swimlanes", selection: groupingBinding) {
                ForEach(SwimlaneGrouping.allCases) { Text("By \($0.label)").tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 360)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
            sprintStrip
        }
        .background(Color.appCardBackground)
    }

    // MARK: - Sprint tracking

    @ViewBuilder
    private var sprintStrip: some View {
        if let sprint = SprintService.activeSprint(in: project) {
            let progress = SprintService.progress(of: sprint)
            HStack(spacing: 16) {
                Label(sprint.name, systemImage: "flag.fill")
                    .font(Appearance.base(.callout).weight(.bold))
                    .foregroundStyle(KyjuePalette.violet)
                Text("\(sprint.startDate.formatted(date: .abbreviated, time: .omitted)) – \(sprint.endDate.formatted(date: .abbreviated, time: .omitted))")
                    .font(Appearance.base(.caption))
                    .foregroundStyle(.secondary)
                Text("\(sprint.daysRemaining) days left")
                    .font(Appearance.base(.caption).bold())
                    .foregroundStyle(sprint.daysRemaining <= 2 ? KyjuePalette.red : .secondary)
                ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                    .frame(maxWidth: 220)
                Text("\(progress.done) of \(progress.total) done")
                    .font(Appearance.base(.caption).monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                if BurndownService.isVisible(to: AuthSession.shared.current) {
                    Button("Burndown") { burndownSprint = sprint }
                        .controlSize(.small)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            .sheet(item: $burndownSprint) { BurndownView(sprint: $0) }
        } else {
            HStack {
                Text("No active sprint")
                    .font(Appearance.base(.callout))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Start 2-Week Sprint") {
                    SprintService.startTwoWeekSprint(in: project, context: modelContext)
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
    }

    private var quickFilters: some View {
        HStack(spacing: 10) {
            Text("QUICK FILTERS")
                .font(Appearance.base(.caption).bold())
                .foregroundStyle(.secondary)
            filterChip("Only my items", isOn: $onlyMine)
            filterChip("Recently updated", isOn: $recentOnly)
            Spacer()
            Button("Custom Fields") { showingCustomFields = true }
                .controlSize(.small)
                .sheet(isPresented: $showingCustomFields) { CustomFieldsManagerView(project: project) }
            if let sprint = SprintService.activeSprint(in: project) {
                Button("Complete Sprint") {
                    SprintService.complete(sprint, context: modelContext)
                }
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(Color.appGroupedBackground)
    }

    private func filterChip(_ title: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            Text(title)
                .font(Appearance.base(.callout))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(isOn.wrappedValue ? KyjuePalette.blue.opacity(0.18) : Color.appFill))
                .foregroundStyle(isOn.wrappedValue ? KyjuePalette.blue : .primary)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Grid

    private var columnHeaderRow: some View {
        HStack(spacing: 0) {
            ForEach(columns) { status in
                columnHeader(status)
            }
        }
        .background(Color.appCardBackground)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func columnHeader(_ status: WorkItemStatus) -> some View {
        let count = visibleItems.filter { $0.status == status }.count
        let limit = wipLimits[status]
        let overLimit = limit.map { count > $0 } ?? false
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Circle()
                    .fill(status.tint)
                    .frame(width: 8, height: 8)
                Text(status.description.uppercased())
                    .font(Appearance.base(.caption).bold())
                Text("\(count)")
                    .font(Appearance.base(.caption).monospacedDigit())
                    .foregroundStyle(.secondary)
                if let limit {
                    Text("Max \(limit)")
                        .font(Appearance.base(.caption2).bold())
                        .foregroundStyle(overLimit ? KyjuePalette.red : .secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            Capsule()
                .fill(overLimit ? KyjuePalette.red : status.tint.opacity(0.5))
                .frame(height: 3)
        }
        .frame(width: columnWidth, alignment: .leading)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("board-column-header-\(status.rawValue)")
    }

    private func laneRow(_ lane: SwimlaneGroup) -> some View {
        let collapsed = collapsedLanes.contains(lane.id)
        return VStack(alignment: .leading, spacing: 0) {
            laneHeader(lane, collapsed: collapsed)
            if !collapsed {
                HStack(alignment: .top, spacing: 0) {
                    Color.clear.frame(width: laneTitleWidth)
                    ForEach(columns) { status in
                        cell(lane: lane, status: status)
                    }
                }
            }
        }
    }

    private func laneHeader(_ lane: SwimlaneGroup, collapsed: Bool) -> some View {
        Button {
            if collapsed { collapsedLanes.remove(lane.id) } else { collapsedLanes.insert(lane.id) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                    .font(Appearance.base(.caption).bold())
                    .foregroundStyle(.secondary)
                    .frame(width: 12)
                Image(systemName: lane.symbol)
                    .foregroundStyle(lane.tint)
                Text(lane.title)
                    .font(Appearance.base(.callout).weight(.bold))
                    .lineLimit(1)
                Text("\(lane.items.count) \(lane.items.count == 1 ? "item" : "items")")
                    .font(Appearance.base(.caption))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(lane.tint.opacity(0.06))
        }
        .buttonStyle(.plain)
    }

    private func cell(lane: SwimlaneGroup, status: WorkItemStatus) -> some View {
        let cards = lane.items.filter { $0.status == status }.sorted { $0.numericId < $1.numericId }
        let key = "\(lane.id)|\(status.rawValue)"
        let limit = wipLimits[status]
        let columnCount = visibleItems.filter { $0.status == status }.count
        let overLimit = limit.map { columnCount > $0 } ?? false
        return VStack(spacing: 8) {
            ForEach(cards) { item in
                NavigationLink {
                    WorkItemDetailView(item: item)
                } label: {
                    BoardCard(item: item)
                }
                .buttonStyle(.plain)
                .draggable(item.id.uuidString) {
                    BoardCard(item: item).frame(width: 240)
                }
                .contextMenu {
                    Menu("Move to") {
                        ForEach(columns.filter { $0 != item.status }) { target in
                            Button(target.description) { move(item, to: target) }
                        }
                    }
                }
            }
            if cards.isEmpty && columnCount == 0 && lane.id == lanes.first?.id {
                Text("Nothing in \(status.description) yet")
                    .font(Appearance.base(.caption))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
            }
        }
        .frame(width: columnWidth - 8, alignment: .top)
        .frame(minHeight: 96, alignment: .top)
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(targetedCell == key ? KyjuePalette.blue.opacity(0.12) : (overLimit ? KyjuePalette.red.opacity(0.05) : Color.clear))
        )
        .dropDestination(for: String.self) { ids, _ in
            targetedCell = nil
            return handleDrop(ids, to: status)
        } isTargeted: { isTargeted in
            if isTargeted { targetedCell = key } else if targetedCell == key { targetedCell = nil }
        }
    }

    private func handleDrop(_ ids: [String], to status: WorkItemStatus) -> Bool {
        guard
            let raw = ids.first,
            let uuid = UUID(uuidString: raw),
            let item = project.items.first(where: { $0.id == uuid })
        else { return false }

        move(item, to: status)
        return true
    }

    /// Moves a card to a column. A move to Done that skips a required field is refused and explained.
    private func move(_ item: WorkItem, to status: WorkItemStatus) {
        let moved = WorkItemService.changeStatus(of: item, to: status, context: modelContext)
        if !moved { blockedMessage = WorkItemRules.doneBlockedMessage(for: item) }
    }
}
