import SwiftUI
import SwiftData
import Charts

/// Kyjue home page: summary numbers and cards for status, flow, due dates, epics, and activity.
struct HomeDashboardView: View {
    let project: Project

    private var items: [WorkItem] { project.items }

    private var openCount: Int { items.filter { $0.status != .done }.count }

    private var doneThisWeekCount: Int {
        let weekStart = Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        return items.filter { ($0.resolutionDate ?? .distantPast) >= weekStart }.count
    }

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
                    card("Work by Type") { typeChart }
                    card("Due in the Next 14 Days") { dueList }
                    card("Epic Progress") { epicList }
                    card("Recent Activity") { activityList }
                }
            }
            .padding(24)
        }
        .background(Color.appGroupedBackground)
    }

    // MARK: - Header and stats

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(project.name)
                .font(Appearance.base(.largeTitle).bold())
            Text(project.projectDescription.isEmpty ? "Project \(project.key)" : project.projectDescription)
                .foregroundStyle(.secondary)
        }
    }

    private var statTiles: some View {
        HStack(spacing: 16) {
            StatTile(title: "Total items", value: "\(items.count)", symbol: "tray.full", tint: KyjuePalette.blue)
            StatTile(title: "Open", value: "\(openCount)", symbol: "circle.dashed", tint: KyjuePalette.amber)
            StatTile(title: "Done this week", value: "\(doneThisWeekCount)", symbol: "checkmark.circle", tint: KyjuePalette.green)
            StatTile(title: "Due soon", value: "\(dueSoon.count)", symbol: "calendar.badge.clock", tint: KyjuePalette.orange)
        }
    }

    // MARK: - Cards

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(Appearance.base(.headline))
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

    private var dueList: some View {
        Group {
            if dueSoon.isEmpty {
                Text("Nothing due in the next two weeks.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(dueSoon.prefix(6)) { item in
                    HStack {
                        Text(item.itemKey)
                            .font(Appearance.base(.caption).monospaced())
                            .foregroundStyle(.secondary)
                        Text(item.summary).lineLimit(1)
                        Spacer()
                        Text((item.dueDate ?? .now).formatted(date: .abbreviated, time: .omitted))
                            .font(Appearance.base(.caption))
                            .foregroundStyle(.secondary)
                    }
                }
            }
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

    private var activityList: some View {
        Group {
            if recentActivity.isEmpty {
                Text("No activity yet.").foregroundStyle(.secondary)
            } else {
                ForEach(recentActivity) { entry in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.sentence)
                            .font(Appearance.base(.subheadline))
                        Text(entry.timestamp.formatted(.relative(presentation: .named)))
                            .font(Appearance.base(.caption))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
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
