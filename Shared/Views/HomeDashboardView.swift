import SwiftUI
import SwiftData
import Charts
import OSLog

/// Kyjue home page: summary numbers and cards for status, flow, types, activity, and epics.
struct HomeDashboardView: View {
    @Environment(\.modelContext) private var modelContext
    let project: Project
    /// True when the description editor is open. A blank description stays hidden unless this is on.
    @State private var showDescriptionEditor = false
    @AppStorage(KyjueSettingsKey.homeActivityTitleColor) private var activityColorHex = HomeTitleStyle.defaultColorHex

    private var items: [WorkItem] { project.items }

    /// Card title size for the signed-in account. Every card title uses it.
    private var cardTitleSize: Double { AuthSession.shared.current?.cardTitleSize ?? HomeTitleStyle.defaultSize }

    /// Title for every card on Home: one size, bold, larger than body text.
    private func cardTitle(_ text: String, color: Color = .primary, alignment: Alignment = .leading) -> some View {
        Text(text)
            .font(Appearance.system(size: cardTitleSize, weight: .bold))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: alignment)
    }

    private var openCount: Int { items.filter { $0.status != .done }.count }

    private var doneThisWeekCount: Int {
        let weekStart = Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        return items.filter { ($0.resolutionDate ?? .distantPast) >= weekStart }.count
    }

    /// Items due within two weeks. Used by the "Due soon" tile.
    private var dueSoon: [WorkItem] {
        let horizon = Calendar.current.date(byAdding: .day, value: 14, to: .now) ?? .now
        return items
            .filter { $0.status != .done && ($0.dueDate ?? .distantFuture) <= horizon }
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
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                statTiles

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 16)], spacing: 16) {
                    card("Status Overview") { statusChart }
                    card("Created vs Resolved (8 weeks)") { flowChart }
                    card("Work Items Types") { typeChart }
                    activityCard
                }
                epicCard
            }
            .padding(24)
        }
        .background(Color.appGroupedBackground)
    }

    // MARK: - Header and stats

    /// The project name and an optional description. Both are editable by any signed-in user.
    /// A blank description shows nothing below the title; the pencil opens the description field.
    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                CommittedTextField(title: "Project name", value: project.name) { value in
                    saveProjectChange { project.name = value }
                }
                .font(Appearance.base(.largeTitle).bold())
                .textFieldStyle(.plain)
                if project.projectDescription.isEmpty && !showDescriptionEditor {
                    Button {
                        showDescriptionEditor = true
                    } label: {
                        Image(systemName: "pencil")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Add a description")
                }
            }
            if !project.projectDescription.isEmpty || showDescriptionEditor {
                CommittedTextField(title: "Description", value: project.projectDescription, axis: .vertical, allowEmpty: true) { value in
                    saveProjectChange { project.projectDescription = value }
                    if value.isEmpty { showDescriptionEditor = false }
                }
                .foregroundStyle(.secondary)
                .textFieldStyle(.plain)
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

    private var statTiles: some View {
        HStack(spacing: 16) {
            StatTile(title: "Total Tickets", value: "\(items.count)", symbol: "tray.full", tint: KyjuePalette.blue)
            StatTile(title: "Open Tickets", value: "\(openCount)", symbol: "circle.dashed", tint: KyjuePalette.amber)
            StatTile(title: "Completed Tickets", value: "\(doneThisWeekCount)", symbol: "checkmark.circle", tint: KyjuePalette.green)
            StatTile(title: "Due soon", value: "\(dueSoon.count)", symbol: "calendar.badge.clock", tint: KyjuePalette.orange)
        }
    }

    // MARK: - Cards

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            cardTitle(title)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 240, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.appCardBackground)
        )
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
        .chartForegroundStyleScale([
            WorkItemStatus.todo.description: KyjuePalette.slate,
            WorkItemStatus.blocked.description: KyjuePalette.red,
            WorkItemStatus.inProgress.description: KyjuePalette.blue,
            WorkItemStatus.review.description: KyjuePalette.violet,
            WorkItemStatus.done.description: KyjuePalette.green
        ])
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
    private var epicCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardTitle("Epic Progress")
            epicList
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 240, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.appCardBackground))
    }

    /// Recent activity as a table: when, ticket, who, and what changed.
    private var activityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardTitle("Recent Activity", color: HomeTitleStyle.color(from: activityColorHex), alignment: .center)
            activityTable
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 240, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.appCardBackground))
    }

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
