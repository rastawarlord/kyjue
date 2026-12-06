import SwiftUI
import SwiftData
import OSLog

enum TimelineScale: String, CaseIterable, Identifiable {
    case weeks, months

    var id: String { rawValue }

    var label: String { self == .weeks ? "Weeks" : "Months" }

    /// The smallest width per day. The chart grows past this to fill the window.
    var minPointsPerDay: CGFloat { self == .weeks ? 6 : 2 }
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
    static func make(for items: [WorkItem], scale: TimelineScale, extraDates: [Date] = [], chartWidth: CGFloat, now: Date = .now) -> TimelineLayout {
        let calendar = Calendar.current
        let starts = items.compactMap(\.targetStart) + extraDates
        let ends = items.compactMap(\.targetEnd) + extraDates
        let lower = calendar.date(byAdding: .day, value: -14, to: starts.min() ?? now) ?? now
        let upper = calendar.date(byAdding: .day, value: 28, to: max(ends.max() ?? now, now)) ?? now
        let start = calendar.dateInterval(of: .weekOfYear, for: lower)?.start ?? lower
        let days = max(1, CGFloat(upper.timeIntervalSince(start) / 86_400))
        let fit = chartWidth / days
        return TimelineLayout(start: start, end: upper, pointsPerDay: max(scale.minPointsPerDay, fit))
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
    /// Width of the window, so the chart can stretch to fill it.
    @State private var chartWidth: CGFloat = 900
    /// When on, the network pulses and sheens stop; the bars still show their progress.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedID: UUID?
    @State private var showingDependencySheet = false
    @State private var dependencyDirection: DependencyDirection = .selectedBlocks
    /// Asked once per account on first use (see onAppear). The answer is saved on AppUser and changed in Settings > General.
    @State private var showingOBEQuestion = false

    /// The account that is signed in. Its saved answer decides whether OBE and Canceled items show.
    private var signedInUser: AppUser? { AuthSession.shared.current }
    /// True only when this account answered Yes. WorkItem.isVisible still limits it to the current (active) sprint.
    private var showingOBE: Bool { signedInUser?.showOBEAndCanceledOnTimeline == true }

    private let rowHeight: CGFloat = 36
    private let labelWidth: CGFloat = 260
    private let rulerHeight: CGFloat = 28

    private var scheduled: [WorkItem] {
        WorkItem.visible(project.items, showingOBEAndCanceled: showingOBE)
            .filter { $0.targetStart != nil && $0.targetEnd != nil }
            .sorted { ($0.targetStart ?? .distantPast) < ($1.targetStart ?? .distantPast) }
    }

    private var unscheduled: [WorkItem] {
        WorkItem.visible(project.items, showingOBEAndCanceled: showingOBE)
            .filter { $0.targetStart == nil || $0.targetEnd == nil }
            .sorted { $0.numericId < $1.numericId }
    }

    private var selected: WorkItem? {
        WorkItem.visible(project.items, showingOBEAndCanceled: showingOBE).first { $0.id == selectedID }
    }

    private var programs: [ProgramIncrement] {
        project.programIncrements.sorted { $0.startDate < $1.startDate }
    }

    private var layout: TimelineLayout {
        let programDates = programs.flatMap { [$0.startDate, $0.endDate] }
        return TimelineLayout.make(for: scheduled, scale: scale, extraDates: programDates, chartWidth: max(chartWidth - labelWidth - 24, 300))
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

            if scheduled.isEmpty && programs.isEmpty {
                ContentUnavailableView(
                    "No scheduled work",
                    systemImage: "calendar.badge.plus",
                    description: Text("Give items a start and end date to see them on the timeline.")
                )
            } else {
                GeometryReader { viewport in
                    ScrollView([.horizontal, .vertical]) {
                        VStack(alignment: .leading, spacing: 0) {
                            ruler
                            ForEach(programs) { programBand(for: $0) }
                            chartRows
                        }
                        .padding(.bottom, 24)
                        .frame(minWidth: viewport.size.width, minHeight: viewport.size.height, alignment: .topLeading)
                    }
                    .background(Appearance.background)
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { chartWidth = $0 }
            }

            if !unscheduled.isEmpty {
                Divider()
                Text("Unscheduled: " + unscheduled.map(\.itemKey).joined(separator: ", "))
                    .font(Appearance.base(.caption))
                    .foregroundStyle(.secondary)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let selected {
                Divider()
                inspector(for: selected)
            }
        }
        // Paint the app's theme behind the chart, so the detail column does not show the system black.
        .background(Appearance.background.ignoresSafeArea())
        .focusedSceneValue(\.selectedItem, selected.map {
            ItemRef(id: $0.id, itemKey: $0.itemKey, summary: $0.summary, status: $0.status)
        })
        .sheet(isPresented: $showingDependencySheet) {
            if let selected {
                AddDependencySheet(anchor: selected, project: project, direction: dependencyDirection)
            }
        }
        .alert("Show OBE and Canceled items on the Timeline for the current sprint?", isPresented: $showingOBEQuestion) {
            Button("Yes") { recordOBEAnswer(true) }
            Button("No", role: .cancel) { recordOBEAnswer(false) }
        }
        .onAppear {
            // Ask only once per account. A nil answer means the question has not been answered yet.
            if signedInUser?.showOBEAndCanceledOnTimeline == nil { showingOBEQuestion = true }
        }
    }

    // MARK: - Toolbar

    private var toolbarBar: some View {
        // Scrolls sideways in narrow (portrait) widths instead of squeezing labels onto several lines.
        ScrollView(.horizontal, showsIndicators: false) {
            toolbarRow
        }
    }

    private var toolbarRow: some View {
        HStack(spacing: 16) {
            Picker("Scale", selection: scaleBinding) {
                ForEach(TimelineScale.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 220)

            Label("Blocking dependency", systemImage: "arrow.right")
                .font(Appearance.base(.caption))
                .foregroundStyle(.secondary)
            Label("Conflict: blocked item starts before its blocker ends", systemImage: "exclamationmark.triangle")
                .font(Appearance.base(.caption))
                .foregroundStyle(.red)

            HStack(spacing: 10) {
                ForEach(WorkItemStatus.allCases) { status in
                    HStack(spacing: 4) {
                        Circle().fill(status.tint).frame(width: 8, height: 8)
                        Text(status.description)
                            .font(Appearance.base(.caption))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
            }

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
                    .font(Appearance.base(.caption2))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .offset(x: labelWidth + layout.x(tick) + 4, y: 7)
            }
            Text("Today")
                .font(Appearance.base(.caption2).weight(.semibold))
                .foregroundStyle(Appearance.accent)
                .fixedSize()
                .offset(x: labelWidth + layout.x(.now) + 4, y: 7)
        }
    }

    private func tickLabel(_ date: Date) -> String {
        scale == .weeks
            ? date.formatted(.dateTime.day().month(.abbreviated))
            : date.formatted(.dateTime.month(.abbreviated).year())
    }

    // MARK: - Program increments and sprints

    /// One stretch of a PI: a sprint, the grooming day between sprints, or empty planning time.
    private struct PlanSegment: Identifiable {
        enum Kind { case sprint, grooming, planningGap }
        let id = UUID()
        let start: Date
        let end: Date
        let label: String
        let kind: Kind
    }

    private func segments(for program: ProgramIncrement) -> [PlanSegment] {
        var result: [PlanSegment] = []
        var cursor = program.startDate
        var previousSprintEnd: Date?
        for sprint in program.orderedSprints {
            if sprint.startDate > cursor {
                // Between sprints this is backlog grooming. Before the first sprint it is planning time.
                let kind: PlanSegment.Kind = previousSprintEnd == nil ? .planningGap : .grooming
                result.append(PlanSegment(start: cursor, end: sprint.startDate, label: kind == .grooming ? "Groom" : "PI planning", kind: kind))
            }
            result.append(PlanSegment(start: sprint.startDate, end: sprint.endDate, label: sprint.name, kind: .sprint))
            cursor = max(cursor, sprint.endDate)
            previousSprintEnd = sprint.endDate
        }
        if cursor < program.endDate {
            result.append(PlanSegment(start: cursor, end: program.endDate, label: "PI planning", kind: .planningGap))
        }
        return result
    }

    private func programBand(for program: ProgramIncrement) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(program.name)
                    .font(Appearance.base(.callout).bold())
                Text("\(program.startDate.formatted(date: .abbreviated, time: .omitted)) – \(program.endDate.formatted(date: .abbreviated, time: .omitted))")
                    .font(Appearance.base(.caption2))
                    .foregroundStyle(.secondary)
            }
            .frame(width: labelWidth, alignment: .leading)
            .padding(.horizontal, 12)

            ZStack(alignment: .topLeading) {
                ForEach(segments(for: program)) { segment in
                    let width = max(2, CGFloat(segment.end.timeIntervalSince(segment.start) / 86_400) * layout.pointsPerDay - 2)
                    segmentView(segment)
                        .frame(width: width, height: 34, alignment: .leading)
                        .offset(x: layout.x(segment.start) + 1, y: 5)
                }
            }
            .frame(width: layout.totalWidth, height: 44, alignment: .topLeading)
        }
        .frame(height: 44)
        .background(Color.appCardBackground.opacity(0.5))
        .overlay(alignment: .bottom) { Divider() }
    }

    @ViewBuilder
    private func segmentView(_ segment: PlanSegment) -> some View {
        switch segment.kind {
        case .sprint:
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(KyjuePalette.blue.gradient)
                .overlay(alignment: .leading) {
                    Text(segment.label)
                        .font(Appearance.base(.caption).bold())
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                }
                .help("\(segment.label): \(segment.start.formatted(date: .abbreviated, time: .omitted)) – \(segment.end.formatted(date: .abbreviated, time: .omitted))")
        case .grooming:
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(KyjuePalette.amber.opacity(0.45))
                .help("Backlog grooming")
        case .planningGap:
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(Color.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .overlay(alignment: .leading) {
                    Text(segment.label)
                        .font(Appearance.base(.caption2))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                }
                .help("Empty time kept for PI planning")
        }
    }

    // MARK: - Rows and dependency arrows

    private var chartRows: some View {
        VStack(spacing: 0) {
            ForEach(scheduled) { item in
                row(for: item)
            }
        }
        .background(alignment: .topLeading) {
            sprintShading
        }
        .overlay(alignment: .topLeading) {
            dependencyOverlay
        }
    }

    /// Light shading behind each sprint's dates, so rows can be read against sprint boundaries.
    private var sprintShading: some View {
        let layout = layout
        let height = CGFloat(scheduled.count) * rowHeight
        let sprints = programs.flatMap(\.orderedSprints)
        return ZStack(alignment: .topLeading) {
            ForEach(sprints, id: \.id) { sprint in
                let width = max(2, CGFloat(sprint.endDate.timeIntervalSince(sprint.startDate) / 86_400) * layout.pointsPerDay)
                Rectangle()
                    .fill(KyjuePalette.blue.opacity(0.07))
                    .frame(width: width, height: height)
                    .offset(x: labelWidth + layout.x(sprint.startDate))
            }
        }
        .frame(width: labelWidth + layout.totalWidth, height: height, alignment: .topLeading)
    }

    private func row(for item: WorkItem) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(item.itemKey)
                    .font(Appearance.base(.caption).monospaced())
                    .foregroundStyle(.secondary)
                Text(item.summary)
                    .font(Appearance.base(.callout))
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
        .background(item.id == selectedID ? Appearance.accent.opacity(0.08) : Color.clear)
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
        let progress: CGFloat = item.childProgress.total > 0
            ? CGFloat(item.childProgress.done) / CGFloat(item.childProgress.total)
            : (item.status == .done ? 1 : 0)
        let tint = item.status.tint
        let barHeight = rowHeight - 12
        // OBE and Canceled bars match the board card: muted fill, dashed border, status tag, slightly faded.
        let isClosed = item.status == .obe || item.status == .canceled

        return ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 6)
                .fill(isClosed ? Color.appCardBackground.opacity(0.45) : tint.opacity(0.28))
            if !isClosed {
                AnimatedProgressFill(width: width, fraction: progress, tint: tint, reduceMotion: reduceMotion)
            }
            HStack(spacing: 4) {
                if blocked {
                    Image(systemName: "lock.fill")
                }
                if isClosed {
                    Text(item.status.description)
                        .font(Appearance.base(.caption2).bold())
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .overlay(Capsule().strokeBorder(KyjuePalette.slate, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
                }
                Text(item.summary)
                    .lineLimit(1)
            }
            .font(Appearance.base(.caption))
            .foregroundStyle(isClosed ? Appearance.text.opacity(0.7) : .white)
            .padding(.horizontal, 6)
        }
        .frame(width: width, height: barHeight)
        .opacity(isClosed ? 0.7 : 1)
        .overlay {
            if isClosed {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(KyjuePalette.slate, style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
            }
            RoundedRectangle(cornerRadius: 6)
                .stroke(conflict ? Color.red : Color.clear, lineWidth: 2)
        }
        .help("\(item.itemKey) \(item.summary): \(Int(progress * 100))% done")
        .offset(x: startX, y: 6)
        .onTapGesture { selectedID = item.id }
    }

    /// Draws dependency arrows and a "today" marker over the rows.
    private var dependencyOverlay: some View {
        let index = rowIndex
        let layout = layout
        let height = CGFloat(scheduled.count) * rowHeight
        let width = labelWidth + layout.totalWidth
        let links = dependencyLinks

        return SwiftUI.TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
        Canvas { context, _ in
            let todayX = labelWidth + layout.x(.now)
            var todayLine = Path()
            todayLine.move(to: CGPoint(x: todayX, y: 0))
            todayLine.addLine(to: CGPoint(x: todayX, y: height))
            context.stroke(todayLine, with: .color(.accentColor.opacity(0.6)), lineWidth: 1.5)

            for (linkIndex, link) in links.enumerated() {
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

                // A pulse travels from the blocker to the blocked item, like a packet on a network map.
                let c1 = CGPoint(x: from.x + 24, y: from.y)
                let c2 = CGPoint(x: to.x - 24, y: to.y)
                let speed = reduceMotion ? 0 : 0.35
                let phase = (timeline.date.timeIntervalSinceReferenceDate * speed + Double(linkIndex) * 0.21)
                    .truncatingRemainder(dividingBy: 1)
                let pulse = Self.bezierPoint(from, c1, c2, to, t: CGFloat(phase))
                if !reduceMotion {
                    context.fill(Path(ellipseIn: CGRect(x: pulse.x - 6, y: pulse.y - 6, width: 12, height: 12)),
                                 with: .color(color.opacity(0.25)))
                }
                context.fill(Path(ellipseIn: CGRect(x: pulse.x - 2.5, y: pulse.y - 2.5, width: 5, height: 5)),
                             with: .color(color))
                for node in [from, to] {
                    context.stroke(Path(ellipseIn: CGRect(x: node.x - 3.5, y: node.y - 3.5, width: 7, height: 7)),
                                   with: .color(color.opacity(0.9)), lineWidth: 1)
                }
            }
        }
        .frame(width: width, height: height)
        }
        .allowsHitTesting(false)
    }

    /// Point on a cubic Bezier curve at `t` (0...1).
    static func bezierPoint(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint, t: CGFloat) -> CGPoint {
        let u = 1 - t
        let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
        return CGPoint(
            x: a * p0.x + b * p1.x + c * p2.x + d * p3.x,
            y: a * p0.y + b * p1.y + c * p2.y + d * p3.y
        )
    }

    // MARK: - Inspector

    private func inspector(for item: WorkItem) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.itemKey)
                    .font(Appearance.base(.caption).monospaced())
                    .foregroundStyle(.secondary)
                Text(item.summary)
                    .font(Appearance.base(.headline).bold())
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
                    .font(Appearance.base(.caption))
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

    /// Saves the first-use answer on the signed-in account. The same setting is changed in Settings > General.
    private func recordOBEAnswer(_ show: Bool) {
        guard let user = signedInUser else { return }
        user.showOBEAndCanceledOnTimeline = show
        do {
            try modelContext.save()
        } catch {
            Logger(subsystem: "org.kyjue", category: "timeline").error("Saving the Timeline OBE choice failed: \(error.localizedDescription, privacy: .public)")
        }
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
        WorkItem.visible(project.items)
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

/// Progress fill for a bar. It grows in when the row first appears, and an open item
/// carries a slow sheen, like a live status board. The sheen stops under reduce motion.
struct AnimatedProgressFill: View {
    let width: CGFloat
    let fraction: CGFloat
    let tint: Color
    let reduceMotion: Bool

    @State private var shown: CGFloat = 0

    private var isOpen: Bool { fraction > 0 && fraction < 1 }

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 6)
                .fill(tint.opacity(0.9))
                .frame(width: width * shown)
            if isOpen && !reduceMotion {
                SwiftUI.TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                    Canvas { context, size in
                        let fillWidth = size.width * shown
                        guard fillWidth > 0 else { return }
                        let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4) / 2.4
                        let x = (fillWidth + 40) * CGFloat(phase) - 20
                        let band = CGRect(x: x, y: 0, width: 18, height: size.height)
                        context.clip(to: Path(roundedRect: CGRect(x: 0, y: 0, width: fillWidth, height: size.height), cornerRadius: 6))
                        context.fill(
                            Path(band),
                            with: .linearGradient(
                                Gradient(colors: [.white.opacity(0), .white.opacity(0.35), .white.opacity(0)]),
                                startPoint: CGPoint(x: band.minX, y: 0),
                                endPoint: CGPoint(x: band.maxX, y: 0)
                            )
                        )
                    }
                }
                .allowsHitTesting(false)
            }
        }
        .frame(width: width, height: 24, alignment: .leading)
        .onAppear {
            withAnimation(.easeOut(duration: 0.9)) { shown = fraction }
        }
        .onChange(of: fraction) { _, newValue in
            withAnimation(.easeOut(duration: 0.6)) { shown = newValue }
        }
    }
}
