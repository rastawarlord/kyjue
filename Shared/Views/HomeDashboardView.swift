import SwiftUI
import SwiftData
import Charts
import OSLog

/// Kyjue home page: summary numbers and cards for status, flow, types, activity, and epics.
struct HomeDashboardView: View {
    @Environment(\.modelContext) private var modelContext
    let project: Project

    private var items: [WorkItem] { WorkItem.visible(project.items) }

    /// Card title size for the signed-in account. Every card title uses it.
    private var cardTitleSize: Double { AuthSession.shared.current?.cardTitleSize ?? HomeTitleStyle.defaultSize }

    /// The saved layout for the signed-in account.
    private var layout: HomeLayout {
        HomeCardLayout.decode(AuthSession.shared.current?.cardLayoutJSON ?? "")
    }

    /// While a divider is being dragged, the layout as it currently looks. Nil when no drag is running.
    @State private var preview: HomeLayout?
    /// The layout when a divider drag started, so each drag step is measured from the start.
    @State private var dragStart: HomeLayout?
    /// Height of the header and stat tiles, so the card grid can fill the rest of the window.
    @State private var topHeight: CGFloat = 0
    /// Shows the rename warning sheet for the project name.
    @State private var renamingProject = false
    /// True while the description field is open from the pencil button.
    @State private var editingDescription = false
    /// Every project, for the recent projects list.
    @Query(sort: \Project.name) private var allProjects: [Project]

    private var shownLayout: HomeLayout { preview ?? layout }

    private func commit(_ newLayout: HomeLayout) {
        preview = nil
        dragStart = nil
        guard let user = AuthSession.shared.current else { return }
        user.cardLayoutJSON = HomeCardLayout.encode(newLayout)
        do {
            try modelContext.save()
        } catch {
            Self.homeLog.error("Could not save card layout: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func apply(_ action: HomeCardAction, to id: HomeCardID) {
        let current = layout
        switch action {
        case .moveUp: commit(HomeCardLayout.move(id, up: true, in: current))
        case .moveDown: commit(HomeCardLayout.move(id, up: false, in: current))
        case .moveToNewRow: commit(HomeCardLayout.moveToNewRow(id, in: current))
        case .delete: commit(HomeCardLayout.delete(id, in: current))
        case .dropped(let dragged): commit(HomeCardLayout.drop(dragged, onto: id, in: current))
        }
    }

    /// Card width and height changes: the menu steps, and the right-edge and bottom-grip drags.
    /// `span` is the width the card's row shares; `pointsPerWeight` converts points into height weight.
    private func resizeCard(_ action: HomeCardResize, id: HomeCardID, span: CGFloat, pointsPerWeight: CGFloat) {
        switch action {
        case .wider:
            commit(HomeCardLayout.resizeCard(id, widthBy: HomeCardLayout.widthStep, in: layout))
        case .narrower:
            commit(HomeCardLayout.resizeCard(id, widthBy: -HomeCardLayout.widthStep, in: layout))
        case .taller:
            commit(HomeCardLayout.resizeCard(id, heightBy: HomeCardLayout.heightStep, in: layout))
        case .shorter:
            commit(HomeCardLayout.resizeCard(id, heightBy: -HomeCardLayout.heightStep, in: layout))
        case .width(let points, let ending):
            let base = dragStart ?? layout
            dragStart = base
            let resized = HomeCardLayout.resizeCard(id, widthBy: Double(points / max(span, 1)), in: base)
            if ending { commit(resized) } else { preview = resized }
        case .height(let points, let ending):
            let base = dragStart ?? layout
            dragStart = base
            let resized = HomeCardLayout.resizeCard(id, heightBy: Double(points / max(pointsPerWeight, 0.001)), in: base)
            if ending { commit(resized) } else { preview = resized }
        }
    }

    /// Live update while a column divider is dragged. `span` is the width the row's cards share.
    private func dragColumns(row: Int, divider: Int, span: CGFloat, amount: CGFloat, ending: Bool) {
        let base = dragStart ?? layout
        dragStart = base
        let resized = HomeCardLayout.resizeColumns(base, row: row, divider: divider, by: Double(amount / max(span, 1)))
        if ending { commit(resized) } else { preview = resized }
    }

    /// Live update while a row divider is dragged. `pointsPerWeight` converts points into height weight.
    private func dragRows(divider: Int, pointsPerWeight: CGFloat, amount: CGFloat, ending: Bool) {
        let base = dragStart ?? layout
        dragStart = base
        let resized = HomeCardLayout.resizeRows(base, divider: divider, by: Double(amount / max(pointsPerWeight, 0.001)))
        if ending { commit(resized) } else { preview = resized }
    }

    private var openCount: Int { items.filter { $0.status.isOpen }.count }

    private var doneThisWeekCount: Int {
        let weekStart = Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        return items.filter { ($0.resolutionDate ?? .distantPast) >= weekStart }.count
    }

    /// Items due within two weeks. Used by the "Due soon" tile.
    private var dueSoon: [WorkItem] {
        let horizon = Calendar.current.date(byAdding: .day, value: 14, to: .now) ?? .now
        return items
            .filter { $0.status.isOpen && ($0.dueDate ?? .distantFuture) <= horizon }
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    private var epics: [WorkItem] {
        items.filter { $0.type == .epic }.sorted { $0.numericId < $1.numericId }
    }

    private var recentActivity: [ActivityLog] {
        items.flatMap(\.activityLogs)
            .sorted { $0.timestamp > $1.timestamp }
            .prefix(8)
            .map { $0 }
    }

    private static let homeLog = Logger(subsystem: "org.kyjue", category: "home")

    private var statusCounts: [StatusSlice] {
        WorkItemStatus.allCases.map { status in
            StatusSlice(status: status, count: items.filter { $0.status == status }.count)
        }
    }

    private var typeCounts: [TypeSlice] {
        WorkItemType.allCases.compactMap { type in
            let count = items.filter { $0.type == type }.count
            return count > 0 ? TypeSlice(type: type, count: count) : nil
        }
    }

    private var weeklyFlow: [WeekPoint] {
        let calendar = Calendar.current
        let thisWeek = calendar.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        return (0..<8).reversed().map { offset in
            let weekStart = calendar.date(byAdding: .weekOfYear, value: -offset, to: thisWeek) ?? thisWeek
            let weekEnd = calendar.date(byAdding: .weekOfYear, value: 1, to: weekStart) ?? weekStart
            let created = items.filter { $0.createdAt >= weekStart && $0.createdAt < weekEnd }.count
            let resolved = items.filter {
                guard let date = $0.resolutionDate else { return false }
                return date >= weekStart && date < weekEnd
            }.count
            return WeekPoint(week: weekStart, created: created, resolved: resolved)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let scale = HomeScale.factor(for: proxy.size)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 20) {
                        header
                        statTiles
                        overviewStrip
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topHeight = $0 }

                    cardGrid(scale: scale, height: gridHeight(in: proxy.size.height, scale: scale))
                    bottomBar
                }
                .padding(24)
            }
        }
        .background(Color.appGroupedBackground)
    }

    /// The grid fills the window below the header. It never gets shorter than a readable row height.
    private func gridHeight(in windowHeight: CGFloat, scale: CGFloat) -> CGFloat {
        let fromWindow = windowHeight - topHeight - 48 - 60
        let minimum = CGFloat(shownLayout.rows.count) * 240 * scale
        return max(fromWindow, minimum)
    }

    private func cardGrid(scale: CGFloat, height: CGFloat) -> some View {
        let gap: CGFloat = 16
        let current = shownLayout
        let rowsSpace = max(height - gap * CGFloat(max(current.rows.count - 1, 0)), 1)
        let totalWeight = max(current.rows.reduce(0) { $0 + $1.height }, 0.001)
        return GeometryReader { proxy in
            VStack(spacing: gap) {
                ForEach(Array(current.rows.enumerated()), id: \.offset) { rowIndex, row in
                    let rowHeight = rowsSpace * CGFloat(row.height / totalWeight)
                    rowView(row, rowIndex: rowIndex, width: proxy.size.width, height: rowHeight, scale: scale, pointsPerWeight: rowsSpace / totalWeight)
                    if rowIndex < current.rows.count - 1 {
                        HomeDivider(isColumn: false) { amount in
                            dragRows(divider: rowIndex, pointsPerWeight: rowsSpace / totalWeight, amount: amount, ending: false)
                        } onEnd: { amount in
                            dragRows(divider: rowIndex, pointsPerWeight: rowsSpace / totalWeight, amount: amount, ending: true)
                        }
                    }
                }
            }
        }
        .frame(height: height)
    }

    private func rowView(_ row: HomeRow, rowIndex: Int, width: CGFloat, height: CGFloat, scale: CGFloat, pointsPerWeight: CGFloat) -> some View {
        let gap: CGFloat = 16
        let cardsSpace = max(width - gap * CGFloat(max(row.cards.count - 1, 0)), 1)
        // Top-aligned so every card in a row starts on the same line, whatever its content height.
        return HStack(alignment: .top, spacing: 0) {
            ForEach(Array(row.cards.enumerated()), id: \.element.id) { index, slot in
                cardView(slot.id, scale: scale, span: cardsSpace, pointsPerWeight: pointsPerWeight)
                    .frame(width: cardsSpace * CGFloat(slot.width), height: height, alignment: .top)
                if index < row.cards.count - 1 {
                    HomeDivider(isColumn: true) { amount in
                        dragColumns(row: rowIndex, divider: index, span: cardsSpace, amount: amount, ending: false)
                    } onEnd: { amount in
                        dragColumns(row: rowIndex, divider: index, span: cardsSpace, amount: amount, ending: true)
                    }
                }
            }
        }
        .frame(width: width, height: height)
    }

    /// Adds back a card that was deleted, and resets the whole layout.
    private var bottomBar: some View {
        let missing = HomeCardID.allCases.filter { !layout.placed.contains($0) }
        return HStack {
            Menu("Add Card") {
                ForEach(missing, id: \.self) { id in
                    Button(id.title) { commit(HomeCardLayout.add(id, in: layout)) }
                }
            }
            .disabled(missing.isEmpty)
            .fixedSize()
            .help("Put a deleted card back at the bottom of the page")
            Spacer()
            Button("Reset Card Layout") { commit(HomeCardLayout.defaultLayout) }
                #if os(macOS)
                .buttonStyle(.link)
                #endif
                .help("Put the cards back in their default order and sizes")
        }
    }

    // MARK: - Header and stats

    /// The project name and an optional description. The name opens the rename warning sheet; the description is edited inline.
    /// A blank description shows only a pencil icon; click it to type, and the change saves when you click away.
    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Button {
                    renamingProject = true
                } label: {
                    Text(project.name)
                        .font(Appearance.base(.largeTitle).bold())
                }
                .buttonStyle(.plain)
                .help("Rename the project. A warning shows first.")
                .accessibilityLabel("Project name, \(project.name)")
                .accessibilityHint("Opens the rename warning")
                Text(project.key)
                    .font(Appearance.base(.callout).monospaced().bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.appFill))
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Project key \(project.key)")
                // The pencil next to the title opens the description field.
                Button {
                    editingDescription = true
                } label: {
                    Image(systemName: "pencil")
                        .font(Appearance.base(.title3))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help("Edit the project description")
                .accessibilityLabel("Edit project description")
            }
            .sheet(isPresented: $renamingProject) {
                RenameProjectSheet(project: project)
            }
            if editingDescription || !project.projectDescription.isEmpty {
                CommittedTextField(title: "", value: project.projectDescription, axis: .vertical, allowEmpty: true, wordLimited: true) { value in
                    saveProjectChange { project.projectDescription = value }
                    editingDescription = false
                }
                .foregroundStyle(.secondary)
                .textFieldStyle(.plain)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("Project description")
                .help("Click to edit the description. Changes save when you click away.")
            }
        }
    }

    /// Saves a project edit and logs the failure instead of silently dropping it.
    private func saveProjectChange(_ change: () -> Void) {
        change()
        do {
            try modelContext.save()
        } catch {
            Self.homeLog.error("Could not save project change: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Sprint progress, recent projects, approvals waiting, and blocked items, in one row under the stat tiles.
    private var overviewStrip: some View {
        let approvals = ApprovalQueueRules.pending(in: items)
        let blocked = items.filter { $0.status == .blocked }
        let recents = ProjectRecents.projects(for: AuthSession.shared.current, among: allProjects)
        return HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 4) {
                overviewTitle("Active sprint")
                if let sprint = SprintService.activeSprint(in: project) {
                    let progress = SprintService.progress(of: sprint)
                    Text("\(sprint.name): \(progress.done) of \(progress.total) done, \(sprint.daysRemaining) days left")
                } else {
                    Text("No active sprint").foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                overviewTitle("Recent projects")
                if recents.isEmpty {
                    Text("None yet").foregroundStyle(.secondary)
                } else {
                    ForEach(recents) { recent in
                        Text("\(recent.key)  \(recent.name)").lineLimit(1)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                overviewTitle("Waiting for approval (\(approvals.count))")
                if approvals.isEmpty {
                    Text("Nothing waiting").foregroundStyle(.secondary)
                } else {
                    ForEach(approvals.prefix(3)) { item in
                        Text("\(item.itemKey)  \(item.summary)").lineLimit(1)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                overviewTitle("Blocked (\(blocked.count))")
                if blocked.isEmpty {
                    Text("Nothing blocked").foregroundStyle(.secondary)
                } else {
                    ForEach(blocked.prefix(3)) { item in
                        Text("\(item.itemKey)  \(item.summary)").lineLimit(1)
                    }
                }
            }
        }
        .font(Appearance.base(.callout))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.appCardBackground))
    }

    private func overviewTitle(_ text: String) -> some View {
        Text(text).font(Appearance.base(.caption).bold()).foregroundStyle(.secondary)
    }

    private var statTiles: some View {
        HStack(spacing: 16) {
            StatTile(title: "Total Tickets", value: "\(items.count)", symbol: "tray.full", tint: KyjuePalette.blue)
            StatTile(title: "Open Tickets", value: "\(openCount)", symbol: "circle.dashed", tint: KyjuePalette.amber)
            StatTile(title: "Completed Tickets", value: "\(doneThisWeekCount)", symbol: "checkmark.circle", tint: KyjuePalette.green)
            StatTile(title: "Due soon", value: "\(dueSoon.count)", symbol: "calendar.badge.clock", tint: KyjuePalette.orange)
        }
    }

    // MARK: - Cards

    /// One card in the grid. Titles use the account's card title size, scaled to the window.
    private func cardView(_ id: HomeCardID, scale: CGFloat, span: CGFloat, pointsPerWeight: CGFloat) -> some View {
        let isActivity = id == .activity
        return HomeCardFrame(
            id: id,
            titleSize: CGFloat(cardTitleSize) * scale,
            titleColor: .primary,
            centerTitle: isActivity,
            onAction: { apply($0, to: id) },
            onResize: { resizeCard($0, id: id, span: span, pointsPerWeight: pointsPerWeight) },
            onOpen: { NotificationCenter.default.post(name: .kyjueShowSection, object: id.section) }
        ) {
            switch id {
            case .status: statusChart
            case .flow: flowChart
            case .types: typesCard
            case .activity: ScrollView { activityTable }
            case .epics: ScrollView { epicList }
            }
        }
    }

    private var statusChart: some View {
        Chart(statusCounts) { slice in
            SectorMark(
                angle: .value("Count", slice.count),
                innerRadius: .ratio(0.6),
                angularInset: 2
            )
            .foregroundStyle(by: .value("Status", slice.status.description))
        }
        // Every status needs a color. Charts traps when a value has no entry in the scale.
        .chartForegroundStyleScale(domain: WorkItemStatus.allCases.map(\.description),
                                   range: WorkItemStatus.allCases.map(\.tint))
        .frame(height: 180)
    }

    private var flowChart: some View {
        Chart {
            ForEach(weeklyFlow) { point in
                LineMark(
                    x: .value("Week", point.week, unit: .weekOfYear),
                    y: .value("Count", point.created)
                )
                .foregroundStyle(by: .value("Series", "Created"))
                .symbol(.circle)

                LineMark(
                    x: .value("Week", point.week, unit: .weekOfYear),
                    y: .value("Count", point.resolved)
                )
                .foregroundStyle(by: .value("Series", "Resolved"))
                .symbol(.square)
            }
        }
        .chartForegroundStyleScale([
            "Created": KyjuePalette.orange,
            "Resolved": KyjuePalette.teal
        ])
        .frame(height: 180)
    }

    /// Work Items Types card. The table header stays pinned at the top of the card. The bar chart and the
    /// type rows scroll below it.
    private var typesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            typeTableLine("Type", "Open", "In progress", "Done")
                .font(Appearance.base(.caption).bold())
                .foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    typeChart
                    typeRows
                }
            }
        }
    }

    private var typeChart: some View {
        Chart(typeCounts) { slice in
            BarMark(
                x: .value("Count", slice.count),
                y: .value("Type", slice.type.description)
            )
            .foregroundStyle(KyjuePalette.violet.gradient)
            .annotation(position: .trailing) {
                Text("\(slice.count)").font(Appearance.base(.caption)).foregroundStyle(.secondary)
            }
        }
        .frame(height: max(120, CGFloat(typeCounts.count) * 32))
    }

    /// One row per type: open (To Do, Blocked, Review), in progress, and done counts.
    private var typeRows: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(typeCounts) { slice in
                let typed = items.filter { $0.type == slice.type }
                typeTableLine(
                    slice.type.description,
                    "\(typed.filter { $0.status.isOpen && $0.status != .inProgress }.count)",
                    "\(typed.filter { $0.status == .inProgress }.count)",
                    "\(typed.filter { $0.status == .done }.count)"
                )
                .font(Appearance.base(.callout))
            }
        }
    }

    /// One line of the type table. The header and the rows use the same column widths, so they line up
    /// even though the header is outside the scrolling area.
    private func typeTableLine(_ type: String, _ open: String, _ inProgress: String, _ done: String) -> some View {
        HStack(spacing: 16) {
            Text(type).frame(width: 130, alignment: .leading)
            Text(open).frame(width: 60, alignment: .leading)
            Text(inProgress).frame(width: 90, alignment: .leading)
            Text(done).frame(width: 60, alignment: .leading)
        }
    }

    private var epicList: some View {
        Group {
            if epics.isEmpty {
                Text("No epics yet.").foregroundStyle(.secondary)
            } else {
                ForEach(epics) { epic in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(epic.itemKey).font(Appearance.base(.caption).monospaced()).foregroundStyle(.secondary)
                            Text(epic.summary).lineLimit(1)
                        }
                        ChildProgressBar(done: epic.childProgress.done, total: epic.childProgress.total)
                    }
                }
            }
        }
    }

    /// Full-width card for epic progress.
    /// Recent activity as a table: when, ticket, who, and what changed. Scrolls inside its card.
    @ViewBuilder
    private var activityTable: some View {
        if recentActivity.isEmpty {
            Text("No activity yet.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
        } else {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    activityHeader("When")
                    activityHeader("Ticket")
                    activityHeader("Who")
                    activityHeader("What changed")
                }
                GridRow { Divider().gridCellColumns(4) }
                ForEach(recentActivity) { entry in
                    GridRow(alignment: .firstTextBaseline) {
                        Text(entry.timestamp.formatted(.relative(presentation: .named)))
                            .font(Appearance.base(.caption))
                            .foregroundStyle(.secondary)
                        Text(entry.item?.itemKey ?? "—")
                            .font(Appearance.base(.caption).monospaced())
                        Text(entry.author)
                            .font(Appearance.base(.caption))
                        Text(Self.changeText(for: entry))
                            .font(Appearance.base(.caption))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    /// What happened, without the author (the Who column already shows it).
    static func changeText(for entry: ActivityLog) -> String {
        if entry.field == "Created" { return "Created \(entry.newValue)" }
        return "\(entry.field): \(entry.oldValue) → \(entry.newValue)"
    }

    private func activityHeader(_ title: String) -> some View {
        Text(title)
            .font(Appearance.base(.caption).bold())
            .foregroundStyle(.secondary)
    }
}

private struct StatusSlice: Identifiable {
    let status: WorkItemStatus
    let count: Int
    var id: String { status.rawValue }
}

private struct TypeSlice: Identifiable {
    let type: WorkItemType
    let count: Int
    var id: String { type.rawValue }
}

private struct WeekPoint: Identifiable {
    let week: Date
    let created: Int
    let resolved: Int
    var id: Date { week }
}

private struct StatTile: View {
    let title: String
    let value: String
    let symbol: String
    var tint: Color = KyjuePalette.blue

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(Appearance.base(.title2))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(value).font(Appearance.base(.title).bold().monospacedDigit())
                Text(title).font(Appearance.base(.caption)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.appCardBackground))
    }
}
