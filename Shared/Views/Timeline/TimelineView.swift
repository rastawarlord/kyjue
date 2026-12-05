import SwiftUI
import SwiftData

enum TimelineScale: String, CaseIterable, Identifiable {
    case weeks, months

    var id: String { rawValue }

    var label: String { self == .weeks ? "Weeks" : "Months" }

    var pointsPerDay: CGFloat { self == .weeks ? 22 : 7 }
}

enum DependencyDirection {
    /// The selected item blocks the chosen item.
    case selectedBlocks
    /// The selected item is blocked by the chosen item.
    case selectedIsBlocked
}

/// Maps dates to horizontal positions for one timeline range.
struct TimelineLayout {
    let start: Date
    let end: Date
    let pointsPerDay: CGFloat

    var totalWidth: CGFloat { CGFloat(end.timeIntervalSince(start) / 86_400) * pointsPerDay }

    func x(_ date: Date) -> CGFloat {
        CGFloat(date.timeIntervalSince(start) / 86_400) * pointsPerDay
    }

    /// Covers all scheduled items with padding on both sides, starting on a week boundary.
    static func make(for items: [WorkItem], scale: TimelineScale, now: Date = .now) -> TimelineLayout {
        let calendar = Calendar.current
        let starts = items.compactMap(\.targetStart)
        let ends = items.compactMap(\.targetEnd)
        let lower = calendar.date(byAdding: .day, value: -14, to: starts.min() ?? now) ?? now
        let upper = calendar.date(byAdding: .day, value: 28, to: max(ends.max() ?? now, now)) ?? now
        let start = calendar.dateInterval(of: .weekOfYear, for: lower)?.start ?? lower
        return TimelineLayout(start: start, end: upper, pointsPerDay: scale.pointsPerDay)
    }

    /// Mondays for the week scale, month starts for the month scale.
    func ticks(for scale: TimelineScale) -> [Date] {
        let calendar = Calendar.current
        let component: Calendar.Component = scale == .weeks ? .weekOfYear : .month
        var result: [Date] = []
        var current = calendar.dateInterval(of: component, for: start)?.start ?? start
        while current <= end {
            if current >= start { result.append(current) }
            guard let next = calendar.date(byAdding: component, value: 1, to: current) else { break }
            current = next
        }
        return result
    }
}

struct TimelineView: View {
    @Environment(\.modelContext) private var modelContext
    let project: Project

    /// Shared with the View menu, so menu choices apply here immediately.
    @AppStorage(KyjueSettingsKey.timelineScale) private var scaleRaw = TimelineScale.weeks.rawValue
    private var scale: TimelineScale {
        TimelineScale(rawValue: scaleRaw) ?? .weeks
    }
    private var scaleBinding: Binding<TimelineScale> {
        Binding(get: { scale }, set: { scaleRaw = $0.rawValue })
    }
    @State private var selectedID: UUID?
    @State private var showingDependencySheet = false
    @State private var dependencyDirection: DependencyDirection = .selectedBlocks

    private let rowHeight: CGFloat = 36
    private let labelWidth: CGFloat = 260
    private let rulerHeight: CGFloat = 28

    private var scheduled: [WorkItem] {
        project.items
            .filter { $0.targetStart != nil && $0.targetEnd != nil }
            .sorted { ($0.targetStart ?? .distantPast) < ($1.targetStart ?? .distantPast) }
    }

    private var unscheduled: [WorkItem] {
        project.items
            .filter { $0.targetStart == nil || $0.targetEnd == nil }
            .sorted { $0.numericId < $1.numericId }
    }

    private var selected: WorkItem? {
        project.items.first { $0.id == selectedID }
    }

    private var layout: TimelineLayout {
        TimelineLayout.make(for: scheduled, scale: scale)
    }

    private var rowIndex: [UUID: Int] {
        Dictionary(uniqueKeysWithValues: scheduled.enumerated().map { ($0.element.id, $0.offset) })
    }

    /// Blocking links between two scheduled rows.
    private var dependencyLinks: [WorkItemLink] {
        scheduled
            .flatMap(\.outgoingLinks)
            .filter { $0.type == .blocks && $0.source != nil && $0.target != nil }
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbarBar
            Divider()

            if scheduled.isEmpty {
                ContentUnavailableView(
                    "No scheduled work",
                    systemImage: "calendar.badge.plus",
                    description: Text("Give items a start and end date to see them on the timeline.")
                )
            } else {
                ScrollView([.horizontal, .vertical]) {
                    VStack(alignment: .leading, spacing: 0) {
                        ruler
                        chartRows
                    }
                    .padding(.bottom, 24)
                }
            }

            if !unscheduled.isEmpty {
                Divider()
                Text("Unscheduled: " + unscheduled.map(\.itemKey).joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let selected {
                Divider()
                inspector(for: selected)
            }
        }
        .focusedSceneValue(\.selectedItem, selected.map {
            ItemRef(id: $0.id, itemKey: $0.itemKey, summary: $0.summary, status: $0.status)
        })
        .sheet(isPresented: $showingDependencySheet) {
            if let selected {
                AddDependencySheet(anchor: selected, project: project, direction: dependencyDirection)
            }
        }
    }

    // MARK: - Toolbar

    private var toolbarBar: some View {
        HStack(spacing: 16) {
            Picker("Scale", selection: scaleBinding) {
                ForEach(TimelineScale.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 220)

            Label("Blocking dependency", systemImage: "arrow.right")
                .font(.caption)
                .foregroundStyle(.secondary)
            Label("Conflict: blocked item starts before its blocker ends", systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.red)

            Spacer()
        }
        .padding(10)
    }

    // MARK: - Ruler

    private var ruler: some View {
        let ticks = layout.ticks(for: scale)
        return ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: labelWidth + layout.totalWidth, height: rulerHeight)
            ForEach(ticks, id: \.self) { tick in
                Text(tickLabel(tick))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .offset(x: labelWidth + layout.x(tick) + 4, y: 7)
            }
        }
    }

    private func tickLabel(_ date: Date) -> String {
        scale == .weeks
            ? date.formatted(.dateTime.day().month(.abbreviated))
            : date.formatted(.dateTime.month(.abbreviated).year())
    }

    // MARK: - Rows and dependency arrows

    private var chartRows: some View {
        VStack(spacing: 0) {
            ForEach(scheduled) { item in
                row(for: item)
            }
        }
        .overlay(alignment: .topLeading) {
            dependencyOverlay
        }
    }

    private func row(for item: WorkItem) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(item.itemKey)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                Text(item.summary)
                    .font(.callout)
                    .lineLimit(1)
            }
            .frame(width: labelWidth, height: rowHeight, alignment: .leading)
            .padding(.leading, 8)
            .contentShape(Rectangle())
            .onTapGesture { selectedID = item.id }

            ZStack(alignment: .topLeading) {
                Color.clear
                    .frame(width: layout.totalWidth, height: rowHeight)
                bar(for: item)
            }
        }
        .background(item.id == selectedID ? Color.accentColor.opacity(0.08) : Color.clear)
    }

    private func bar(for item: WorkItem) -> some View {
        let startX = layout.x(item.targetStart ?? .now)
        let endX = layout.x(item.targetEnd ?? .now)
        let width = max(endX - startX, 10)
        let conflict = item.incomingLinks.contains { link in
            guard link.type == .blocks, let blocker = link.source else { return false }
            return DependencyRules.isConflict(blocker: blocker, blocked: item)
        }
        let blocked = !DependencyRules.openBlockers(of: item).isEmpty

        return RoundedRectangle(cornerRadius: 6)
            .fill(barColor(for: item).opacity(0.85))
            .frame(width: width, height: rowHeight - 12)
            .overlay(alignment: .leading) {
                HStack(spacing: 4) {
                    if blocked {
                        Image(systemName: "lock.fill")
                    }
                    Text(item.summary)
                        .lineLimit(1)
                }
                .font(.caption)
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(conflict ? Color.red : Color.clear, lineWidth: 2)
            }
            .offset(x: startX, y: 6)
            .onTapGesture { selectedID = item.id }
    }

    private func barColor(for item: WorkItem) -> Color {
        switch item.status {
        case .todo: .gray
        case .blocked: .red
        case .review: KyjuePalette.violet
        case .inProgress: .blue
        case .done: .green
        }
    }

    /// Draws dependency arrows and a "today" marker over the rows.
    private var dependencyOverlay: some View {
        let index = rowIndex
        let layout = layout
        let height = CGFloat(scheduled.count) * rowHeight
        let width = labelWidth + layout.totalWidth
        let links = dependencyLinks

        return Canvas { context, _ in
            let todayX = labelWidth + layout.x(.now)
            var todayLine = Path()
            todayLine.move(to: CGPoint(x: todayX, y: 0))
            todayLine.addLine(to: CGPoint(x: todayX, y: height))
            context.stroke(todayLine, with: .color(.accentColor.opacity(0.6)), lineWidth: 1.5)

            for link in links {
                guard let blocker = link.source, let blocked = link.target,
                      let fromRow = index[blocker.id], let toRow = index[blocked.id],
                      let blockerEnd = blocker.targetEnd, let blockedStart = blocked.targetStart else { continue }

                let from = CGPoint(x: labelWidth + layout.x(blockerEnd), y: CGFloat(fromRow) * rowHeight + rowHeight / 2)
                let to = CGPoint(x: labelWidth + layout.x(blockedStart), y: CGFloat(toRow) * rowHeight + rowHeight / 2)
                let conflict = DependencyRules.isConflict(blocker: blocker, blocked: blocked)
                let color: Color = conflict ? .red : .secondary

                var path = Path()
                path.move(to: from)
                path.addCurve(
                    to: to,
                    control1: CGPoint(x: from.x + 24, y: from.y),
                    control2: CGPoint(x: to.x - 24, y: to.y)
                )
                context.stroke(path, with: .color(color), lineWidth: 1.5)

                var head = Path()
                head.move(to: to)
                head.addLine(to: CGPoint(x: to.x - 8, y: to.y - 4))
                head.addLine(to: CGPoint(x: to.x - 8, y: to.y + 4))
                head.closeSubpath()
                context.fill(head, with: .color(color))
            }
        }
        .frame(width: width, height: height)
        .allowsHitTesting(false)
    }

    // MARK: - Inspector

    private func inspector(for item: WorkItem) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.itemKey)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                Text(item.summary)
                    .font(.headline)
                    .lineLimit(1)
            }
            .frame(width: 240, alignment: .leading)

            DatePicker("Start", selection: dateBinding(item, \.targetStart, field: "Start Date"), displayedComponents: .date)
                .labelsHidden()
            Text("→").foregroundStyle(.secondary)
            DatePicker("End", selection: dateBinding(item, \.targetEnd, field: "End Date"), displayedComponents: .date)
                .labelsHidden()

            if let start = item.targetStart, let end = item.targetEnd, end < start {
                Label("End is before start", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Spacer()

            Button("Blocks…") {
                dependencyDirection = .selectedBlocks
                showingDependencySheet = true
            }
            Button("Blocked by…") {
                dependencyDirection = .selectedIsBlocked
                showingDependencySheet = true
            }
            Button("Clear Dates", role: .destructive) {
                WorkItemService.change(item, \.targetStart, to: nil, field: "Start Date", context: modelContext, describe: describeDate)
                WorkItemService.change(item, \.targetEnd, to: nil, field: "End Date", context: modelContext, describe: describeDate)
            }
        }
        .padding(12)
    }

    /// Start/end editing for the inspector. Writes go through the activity-recording service.
    private func dateBinding(_ item: WorkItem, _ keyPath: ReferenceWritableKeyPath<WorkItem, Date?>, field: String) -> Binding<Date> {
        Binding(
            get: { item[keyPath: keyPath] ?? .now },
            set: { newDate in
                WorkItemService.change(item, keyPath, to: Optional(newDate), field: field, context: modelContext, describe: describeDate)
            }
        )
    }

    private func describeDate(_ date: Date?) -> String {
        date.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "None"
    }
}

/// Picks the other item for a new "blocks" dependency.
struct AddDependencySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let anchor: WorkItem
    let project: Project
    let direction: DependencyDirection

    @State private var otherID: UUID?
    @State private var errorMessage: String?

    private var candidates: [WorkItem] {
        project.items
            .filter { $0.id != anchor.id }
            .sorted { $0.numericId < $1.numericId }
    }

    private var title: String {
        direction == .selectedBlocks ? "\(anchor.itemKey) blocks…" : "\(anchor.itemKey) is blocked by…"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Work item", selection: $otherID) {
                        Text("Choose…").tag(nil as UUID?)
                        ForEach(candidates) { item in
                            Text("\(item.itemKey)  \(item.summary)").tag(Optional(item.id))
                        }
                    }
                } footer: {
                    Text("Dependencies cannot form loops.")
                }

                if let errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }
            .navigationTitle(title)
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { add() }
                        .disabled(otherID == nil)
                }
            }
        }
        .frame(minWidth: 420, minHeight: 240)
    }

    private func add() {
        guard let otherID, let other = candidates.first(where: { $0.id == otherID }) else { return }
        let blocker = direction == .selectedBlocks ? anchor : other
        let blocked = direction == .selectedBlocks ? other : anchor
        do {
            try DependencyService.addBlocking(blocker: blocker, blocked: blocked, context: modelContext)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
