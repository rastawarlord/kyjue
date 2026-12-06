import SwiftUI
import SwiftData
#if os(iOS)
import UIKit
#endif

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

/// Holds the latest card frames without triggering a view update.
final class CardFrameStore {
    var frames: [UUID: CGRect] = [:]
}

/// Where a card would land in a column: how many cards sit above the drop point.
struct DropSlot: Equatable {
    let key: String
    let index: Int
}

/// Card frames reported up to each column, so the drop can find the slot under the finger.
struct CardFramesKey: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// A column outline that pulses while a card is over it, so the user sees where the drop will land.
struct FlashingEdge: View {
    var body: some View {
        PhaseAnimator([0.35, 1.0]) { opacity in
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(KyjuePalette.blue, lineWidth: 3)
                .shadow(color: KyjuePalette.blue, radius: 8)
                .opacity(opacity)
        } animation: { _ in
            .easeInOut(duration: 0.5)
        }
    }
}

struct KanbanBoardView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.verticalSizeClass) private var verticalSizeClass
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
    /// Shows OBE and Canceled items, but only those on the current (active) sprint (owner decision, 2026-12-06).
    @State private var showOBEAndCanceled = false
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
    @State private var dropSlot: DropSlot?
    /// Card positions for drop targeting. A plain box, not @State: writing state during layout makes SwiftUI fault.
    @State private var cardFrames = CardFrameStore()
    @State private var liftedCardID: UUID?

    private let columns: [WorkItemStatus] = [.todo, .blocked, .inProgress, .review, .done]
    /// The chip applies only when there is a current (active) sprint. Without one, it is hidden and has no effect.
    private var hasActiveSprint: Bool { SprintService.activeSprint(in: project) != nil }
    private var showingOBE: Bool { showOBEAndCanceled && hasActiveSprint }
    /// The statuses whose cards a column shows. While OBE and Canceled are shown, the Done column also shows those cards.
    private func statuses(in column: WorkItemStatus) -> [WorkItemStatus] {
        column == .done && showingOBE ? [.done, .obe, .canceled] : [column]
    }
    /// A closed card (OBE or Canceled) dropped into Done stays closed. Only "Move to" reopens it.
    private func dropKeepsClosed(_ item: WorkItem, into status: WorkItemStatus) -> Bool {
        status == .done && (item.status == .obe || item.status == .canceled)
    }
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
        return WorkItem.visible(project.items, showingOBEAndCanceled: showingOBE).filter { item in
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
            // Items with no epic get no lane. The "No epic" lane was removed on request.
            for item in items {
                let epic = item.type == .epic ? item : item.parent?.type == .epic ? item.parent : nil
                guard let epic else { continue }
                if buckets[epic.id] == nil { order.append(epic.id); buckets[epic.id] = [] }
                buckets[epic.id, default: []].append(item)
            }
            return order.compactMap { id in
                guard let epic = items.first(where: { $0.id == id }) else { return nil }
                return SwimlaneGroup(id: id.uuidString, title: "\(epic.itemKey)  \(epic.summary)", symbol: "bolt.fill", tint: KyjuePalette.violet, items: buckets[id] ?? [])
            }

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

    private var openCount: Int { WorkItem.visible(project.items, showingOBEAndCanceled: showingOBE).filter { $0.status.isOpen }.count }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {
            boardHeading
            quickFilters
            #if os(iOS)
            dragHint
            #endif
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

    /// Tells iPad users how to move a card. The grip icon on each card starts the drag.
    /// iPhone only. The phone gets a shorter header and filter row; iPad and Mac keep the full layout.
    private var isPhone: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }

    @AppStorage("kyjue.phoneHintHidden") private var phoneHintHidden = false

    private var dragHint: some View {
        if isPhone {
            return AnyView(phoneDragHint)
        }
        return AnyView(desktopDragHint)
    }

    private var phoneDragHint: some View {
        Group {
            if !phoneHintHidden {
                HStack(spacing: 8) {
                    Image(systemName: "hand.draw").foregroundStyle(Appearance.text.opacity(0.85))
                    Text("Press and hold a card, then drag it. Drop between cards to reorder.")
                        .font(Appearance.base(.caption))
                        .foregroundStyle(Appearance.text.opacity(0.85))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Button { phoneHintHidden = true } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Appearance.text.opacity(0.85))
                    }
                    .accessibilityLabel("Hide drag tip")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Appearance.background)
            }
        }
    }

    private var desktopDragHint: some View {
        Label("Drag the ≡ grip on a card to move it to another column or swimlane. Drop it between cards to reorder.", systemImage: "hand.draw")
            .font(Appearance.base(.caption))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .background(Appearance.background)
            .accessibilityLabel("To move a card, drag its grip handle to another column or swimlane. Drop it between cards to reorder.")
    }

    @ViewBuilder
    private var boardHeading: some View {
        #if os(iOS)
        if isPhone { phoneHeading } else { desktopHeading }
        #else
        desktopHeading
        #endif
    }

    /// Phone header: one title line, a full-width grouping picker, and a one-line sprint summary.
    private var phoneHeading: some View {
        if verticalSizeClass == .compact {
            // Landscape: one row, so the lanes keep the height.
            return AnyView(
                HStack(alignment: .center, spacing: 16) {
                    HStack(spacing: 8) {
                        Text(boardTitle).font(Appearance.base(.headline).weight(.bold)).lineLimit(1)
                        Button { draftTitle = boardTitle; renaming = true } label: {
                            Image(systemName: "pencil.circle.fill").font(.system(size: 18)).foregroundStyle(Appearance.accent)
                        }
                        .accessibilityLabel("Rename board")
                    }
                    Picker("Swimlanes", selection: groupingBinding) {
                        ForEach(SwimlaneGrouping.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 360)
                    Spacer(minLength: 0)
                    phoneSprintLine
                        .frame(maxWidth: 260)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.appCardBackground)
            )
        }
        return AnyView(portraitPhoneHeading)
    }

    private var portraitPhoneHeading: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Tap the pencil to rename the board. The alert is attached to the board view.
            HStack(spacing: 8) {
                Text(boardTitle)
                    .font(Appearance.base(.title3).weight(.bold))
                    .lineLimit(1)
                Button {
                    draftTitle = boardTitle
                    renaming = true
                } label: {
                    Image(systemName: "pencil.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(Appearance.accent)
                }
                .accessibilityLabel("Rename board")
            }
            Text("\(project.name) · \(openCount) open")
                .font(Appearance.base(.subheadline).weight(.semibold))
                .lineLimit(1)
            Picker("Swimlanes", selection: groupingBinding) {
                ForEach(SwimlaneGrouping.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            phoneSprintLine
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.appCardBackground)
    }

    @ViewBuilder
    private var phoneSprintLine: some View {
        if let sprint = SprintService.activeSprint(in: project) {
            let progress = SprintService.progress(of: sprint)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Label(sprint.name, systemImage: "flag.fill")
                        .font(Appearance.base(.caption).weight(.bold))
                        .foregroundStyle(KyjuePalette.violet)
                    Spacer(minLength: 0)
                    Text("\(progress.done)/\(progress.total) done · \(sprint.daysRemaining)d left")
                        .font(Appearance.base(.caption).monospacedDigit())
                        .foregroundStyle(sprint.daysRemaining <= 2 ? KyjuePalette.red : Appearance.text.opacity(0.85))
                }
                ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                    .tint(KyjuePalette.violet)
            }
        }
    }

    private var desktopHeading: some View {
        VStack(spacing: 0) {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(project.name) · \(WorkItem.visible(project.items, showingOBEAndCanceled: showingOBE).count) work items · \(openCount) open")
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

    @ViewBuilder
    private var quickFilters: some View {
        Group {
            #if os(iOS)
            if isPhone { phoneFilters } else { desktopFilters }
            #else
            desktopFilters
            #endif
        }
        // With no active sprint the chip is hidden, so turn its state off to avoid a hidden filter when a sprint starts.
        .onChange(of: hasActiveSprint) { _, active in
            if !active { showOBEAndCanceled = false }
        }
    }

    /// Phone filters: short chips in one scrolling row. Less-used actions sit behind the ••• menu.
    private var phoneFilters: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    filterChip("Mine", isOn: $onlyMine)
                    filterChip("Recent", isOn: $recentOnly)
                    if hasActiveSprint {
                        filterChip("Show OBE and Canceled", isOn: $showOBEAndCanceled)
                    }
                }
                .padding(.vertical, 2)
            }
            Menu {
                Button("Custom Fields") { showingCustomFields = true }
                if let sprint = SprintService.activeSprint(in: project) {
                    Button("Complete Sprint") { SprintService.complete(sprint, context: modelContext) }
                    if BurndownService.isVisible(to: AuthSession.shared.current) {
                        Button("Burndown") { burndownSprint = sprint }
                    }
                } else {
                    Button("Start 2-Week Sprint") { SprintService.startTwoWeekSprint(in: project, context: modelContext) }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .accessibilityLabel("More board actions")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.appGroupedBackground)
        .sheet(isPresented: $showingCustomFields) { CustomFieldsManagerView(project: project) }
        .sheet(item: $burndownSprint) { BurndownView(sprint: $0) }
    }

    private var desktopFilters: some View {
        HStack(spacing: 10) {
            Text("QUICK FILTERS")
                .font(Appearance.base(.caption).bold())
                .foregroundStyle(.secondary)
            filterChip("Only my items", isOn: $onlyMine)
            filterChip("Recently updated", isOn: $recentOnly)
            if hasActiveSprint {
                filterChip("Show OBE and Canceled", isOn: $showOBEAndCanceled)
            }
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
        let members = statuses(in: status)
        let count = visibleItems.filter { members.contains($0.status) }.count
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
        let members = statuses(in: status)
        let cards = lane.items.filter { members.contains($0.status) }.sorted(by: Self.boardOrder)
        let key = "\(lane.id)|\(status.rawValue)"
        let limit = wipLimits[status]
        let columnCount = visibleItems.filter { members.contains($0.status) }.count
        let overLimit = limit.map { columnCount > $0 } ?? false
        return VStack(spacing: 8) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, item in
                let slot = DropSlot(key: key, index: index)
                if dropSlot == slot { insertionBar }
                cardView(item)
                .contextMenu {
                    Menu("Move to") {
                        ForEach(columns.filter { $0 != item.status }) { target in
                            Button(target.description) { move(item, to: target) }
                        }
                    }
                }
            }
            let endSlot = DropSlot(key: key, index: cards.count)
            if dropSlot == endSlot { insertionBar }
            if cards.isEmpty && columnCount == 0 && lane.id == lanes.first?.id {
                Text("Nothing in \(status.description) yet")
                    .font(Appearance.base(.caption))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
            }
        }
        .coordinateSpace(name: "kanbanCell")
        .onPreferenceChange(CardFramesKey.self) { frames in
            for (id, frame) in frames { cardFrames.frames[id] = frame }
        }
        .frame(width: columnWidth - 8, alignment: .top)
        .frame(minHeight: 96, alignment: .top)
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(overLimit ? KyjuePalette.red.opacity(0.05) : Color.clear)
        )
        .overlay {
            if targetedCell == key {
                FlashingEdge()
            }
        }
        #if os(iOS)
        // The whole cell is the drop area, so empty columns and gaps between cards accept drops.
        .contentShape(Rectangle())
        .onDrop(of: [.plainText], delegate: CardColumnDropDelegate(
            slotIndex: { point in
                // iPhone cards do not report their frames, so each card is estimated at a fixed height.
                let midYs: [CGFloat] = cards.enumerated().map { index, card in
                    cardFrames.frames[card.id]?.midY ?? (CGFloat(index) + 0.5) * 150
                }
                return KanbanDropRules.slotIndex(cardMidYs: midYs, pointY: point.y)
            },
            onHover: { index in
                if let index {
                    dropSlot = DropSlot(key: key, index: index)
                    targetedCell = key
                } else if dropSlot?.key == key {
                    dropSlot = nil
                    if targetedCell == key { targetedCell = nil }
                }
            },
            onMove: { id, index in
                targetedCell = nil
                dropSlot = nil
                drop(id, into: lane, status: status, cards: cards, index: index)
            }
        ))
        #else
        .dropDestination(for: String.self) { ids, _ in
            targetedCell = nil
            return handleDrop(ids, to: status)
        } isTargeted: { isTargeted in
            if isTargeted { targetedCell = key } else if targetedCell == key { targetedCell = nil }
        }
        #endif
    }

    private static func boardOrder(_ a: WorkItem, _ b: WorkItem) -> Bool {
        a.sortOrder != b.sortOrder ? a.sortOrder < b.sortOrder : a.numericId < b.numericId
    }

    private var insertionBar: some View {
        Capsule()
            .fill(KyjuePalette.blue)
            .frame(height: 4)
            .shadow(color: KyjuePalette.blue.opacity(0.9), radius: 6)
            .padding(.horizontal, 4)
    }

    /// Moves a dropped card into a lane and column at a slot, and sets its sort position between its neighbours.
    /// On the epic grouping, the lane decides the epic: a lane's epic, or no epic for "No epic".
    private func drop(_ id: UUID, into lane: SwimlaneGroup, status: WorkItemStatus, cards: [WorkItem], index: Int) {
        guard let item = project.items.first(where: { $0.id == id }) else { return }
        #if os(iOS)
        #endif
        // The lane sets the card's field: epic (parent), type, priority, or assignee.
        switch grouping {
        case .epic:
            if item.type != .epic {
                if lane.id == "none" {
                    item.parent = nil
                } else if let epic = project.items.first(where: { $0.id.uuidString == lane.id }), epic.type == .epic {
                    item.parent = epic
                }
            }
        case .type:
            if let type = WorkItemType(rawValue: lane.id) { item.type = type }
        case .priority:
            if let priority = WorkItemPriority(rawValue: lane.id) { item.priority = priority }
        case .assignee:
            let name = lane.id.hasPrefix("assignee-") ? String(lane.id.dropFirst("assignee-".count)) : ""
            item.assignee = name
        }
        if item.status != status && !dropKeepsClosed(item, into: status) {
            let moved = WorkItemService.changeStatus(of: item, to: status, context: modelContext)
            if !moved {
                blockedMessage = WorkItemRules.doneBlockedMessage(for: item, target: status)
                return
            }
        }
        // Neighbours of the slot, ignoring the dragged card itself.
        let above = cards.prefix(index).last { $0.id != id }
        let below = cards.dropFirst(index).first { $0.id != id }
        item.sortOrder = KanbanDropRules.sortOrder(above: above?.sortOrder, below: below?.sortOrder, fallback: Double(item.numericId))
        item.updatedAt = .now
    }

    /// One card. On iPad the drag starts only from a grip icon. A whole-card drag fights the board's scroll
    /// gesture, so the board scrolls instead of the card moving. The card body stays a tap target.
    @ViewBuilder
    private func cardView(_ item: WorkItem) -> some View {
        #if os(iOS)
        if isPhone {
            // iPhone: the whole card is the drag handle. A tap opens it; a press-and-hold lifts it.
            NavigationLink {
                WorkItemDetailView(item: item)
            } label: {
                BoardCard(item: item)
            }
            .buttonStyle(.plain)
            .scaleEffect(liftedCardID == item.id ? 1.05 : 1)
            .shadow(color: .black.opacity(liftedCardID == item.id ? 0.35 : 0), radius: 10, y: 6)
            .animation(.spring(duration: 0.2), value: liftedCardID)
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.3)
                    .onEnded { _ in
                        // The card lifts and buzzes as soon as the hold is recognized, so you know the drag is armed.
                        liftedCardID = item.id
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        Task {
                            try? await Task.sleep(for: .seconds(1.5))
                            if liftedCardID == item.id { liftedCardID = nil }
                        }
                    }
            )
            .draggable(item.id.uuidString) {
                BoardCard(item: item).frame(width: 220)
            }
            .contextMenu { moveMenu(item) }
        } else {
        ZStack(alignment: .topTrailing) {
            NavigationLink {
                WorkItemDetailView(item: item)
            } label: {
                BoardCard(item: item)
            }
            .buttonStyle(.plain)
            Image(systemName: "line.3.horizontal")
                .font(Appearance.base(.callout).weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .draggable(item.id.uuidString) {
                    BoardCard(item: item).frame(width: 240)
                }
                .accessibilityLabel("Drag \(item.itemKey)")
        }
        .background(
            GeometryReader { geo in
                Color.clear.preference(key: CardFramesKey.self, value: [item.id: geo.frame(in: .named("kanbanCell"))])
            }
        )
        .contextMenu { moveMenu(item) }
        }
        #else
        NavigationLink {
            WorkItemDetailView(item: item)
        } label: {
            BoardCard(item: item)
        }
        .buttonStyle(.plain)
        .draggable(item.id.uuidString) {
            BoardCard(item: item).frame(width: 240)
        }
        .contextMenu { moveMenu(item) }
        #endif
    }

    private func moveMenu(_ item: WorkItem) -> some View {
        Menu("Move to") {
            ForEach(columns.filter { $0 != item.status }) { target in
                Button(target.description) { move(item, to: target) }
            }
        }
    }

    private func handleDrop(_ ids: [String], to status: WorkItemStatus) -> Bool {
        guard
            let raw = ids.first,
            let uuid = UUID(uuidString: raw),
            let item = project.items.first(where: { $0.id == uuid })
        else { return false }

        // A closed card dropped into Done stays closed; this drop path does not reorder cards.
        if dropKeepsClosed(item, into: status) { return true }
        move(item, to: status)
        return true
    }

    /// Moves a card to a column. A move to Done that skips a required field is refused and explained.
    private func move(_ item: WorkItem, to status: WorkItemStatus) {
        let moved = WorkItemService.changeStatus(of: item, to: status, context: modelContext)
        if !moved { blockedMessage = WorkItemRules.doneBlockedMessage(for: item, target: status) }
    }
}

#if os(iOS)
import UniformTypeIdentifiers

/// Drop handling for one Kanban column on iOS 17+. Receives the card's id as plain text from `.draggable`.
@MainActor
struct CardColumnDropDelegate: DropDelegate {
    /// Returns the slot index for a point in the column's coordinate space.
    let slotIndex: (CGPoint) -> Int
    /// Called with the slot while a card hovers, or nil when it leaves.
    let onHover: (Int?) -> Void
    /// Called on drop with the card id and the slot index.
    let onMove: (UUID, Int) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        info.hasItemsConforming(to: [.plainText])
    }

    func dropEntered(info: DropInfo) {
        onHover(slotIndex(info.location))
    }

    func dropExited(info: DropInfo) {
        onHover(nil)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        onHover(slotIndex(info.location))
        return DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        onHover(nil)
        guard let provider = info.itemProviders(for: [.plainText]).first else { return false }
        let index = slotIndex(info.location)
        _ = provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let raw = object as? String, let id = UUID(uuidString: raw) else { return }
            Task { @MainActor in onMove(id, index) }
        }
        return true
    }
}
#endif
