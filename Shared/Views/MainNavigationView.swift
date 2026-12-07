import SwiftUI
import SwiftData
#if os(iOS)
import UIKit
#endif

enum AppSection: String, CaseIterable, Identifiable {
    case home, board, workItems, epics, timeline

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Home"
        case .board: "Kanban Board"
        case .workItems: "Backlog"
        case .epics: "Epics"
        case .timeline: "Timeline"
        }
    }

    var symbolName: String {
        switch self {
        case .home: "house.fill"
        case .board: "rectangle.split.3x1.fill"
        case .workItems: "list.bullet.rectangle.fill"
        case .epics: "bolt.fill"
        case .timeline: "calendar.day.timeline.left"
        }
    }

    /// Icon tile color in the sidebar.
    var tint: Color {
        switch self {
        case .home: KyjuePalette.blue
        case .board: KyjuePalette.teal
        case .workItems: KyjuePalette.cyan
        case .epics: KyjuePalette.violet
        case .timeline: KyjuePalette.orange
        }
    }
}

/// iPhone: TabView with a NavigationStack per tab. iPad and Mac: NavigationSplitView with a sidebar.
struct MainNavigationView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Project.name) private var projects: [Project]
    @AppStorage("kyjue.selectedProjectID") private var selectedProjectID = ""
    @State private var section: AppSection = UITestHooks.startSection ?? .home
    @State private var showingNewProject = false
    @State private var showingNewWorkItem = false
    @State private var dependencyRequest: DependencyRequest?
    @State private var projectPickerOpen = false
    @State private var blockedMessage: String?
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var showingSettings = false
    @State private var openNewProjectAfterPicker = false
    @State private var showingReportBug = false

    /// Mac and iPad always use the sidebar layout; iPhone uses tabs in compact width.
    /// Mac and iPad always show the sidebar, as the Mac does. Only iPhone uses the tab bar.
    private var usesSplitLayout: Bool {
        #if os(macOS)
        true
        #else
        sizeClass == .regular || UIDevice.current.userInterfaceIdiom == .pad
        #endif
    }

    /// Applies an Item menu action to one work item of the selected project.
    private func handleItemCommand(_ command: ItemCommand) {
        guard let item = selectedProject?.items.first(where: { $0.id == command.itemID }) else { return }
        switch command.action {
        case .setStatus(let status):
            let moved = WorkItemService.changeStatus(of: item, to: status, context: modelContext)
            if !moved { blockedMessage = WorkItemRules.doneBlockedMessage(for: item, target: status) }
        case .addBlocker:
            dependencyRequest = DependencyRequest(anchorID: item.id, direction: .selectedIsBlocked)
        case .addBlocked:
            dependencyRequest = DependencyRequest(anchorID: item.id, direction: .selectedBlocks)
        }
    }

    private var selectedProject: Project? {
        projects.first { $0.id.uuidString == selectedProjectID } ?? projects.first
    }

    var body: some View {
        Group {
            if usesSplitLayout {
                splitLayout
            } else {
                tabLayout
            }
        }
        .onAppear { advanceSprints() }
        .onReceive(Timer.publish(every: 300, on: .main, in: .common).autoconnect()) { _ in
            advanceSprints()
        }
        .onChange(of: selectedProjectID) { _, _ in advanceSprints() }
        #if os(macOS)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                SettingsLink { Label("Settings", systemImage: "gearshape") }
                    .help("Settings")
            }
        }
        #endif
        .alert("Can't move to Done", isPresented: Binding(
            get: { blockedMessage != nil },
            set: { if !$0 { blockedMessage = nil } }
        )) {
            Button("OK") { blockedMessage = nil }
        } message: {
            Text(blockedMessage ?? "")
        }
        #if os(iOS)
        .sheet(isPresented: $showingSettings) { IOSSettingsView() }
        #endif
        .sheet(isPresented: $showingNewProject) {
            CreateProjectSheet { project in
                select(project)
            }
        }
        .sheet(isPresented: $showingNewWorkItem) {
            if let project = selectedProject {
                CreateWorkItemSheet(project: project)
            }
        }
        .sheet(isPresented: $showingReportBug) {
            // With no project open, the sheet asks the user to choose one from every project.
            ReportBugSheet(project: selectedProject, projects: projects)
        }
        .focusedSceneValue(\.projectMenu, ProjectMenuState(
            projects: ProjectRecents.projects(for: AuthSession.shared.current, among: projects)
                .map { ProjectRef(id: $0.id, name: $0.name, key: $0.key) },
            selectedID: selectedProject?.id
        ))
        .sheet(item: $dependencyRequest) { request in
            if let anchor = selectedProject?.items.first(where: { $0.id == request.anchorID }), let project = selectedProject {
                AddDependencySheet(anchor: anchor, project: project, direction: request.direction)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .kyjueItemCommand)) { note in
            if let command = note.object as? ItemCommand { handleItemCommand(command) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .kyjueSelectProject)) { note in
            if let id = note.object as? UUID, let project = projects.first(where: { $0.id == id }) {
                select(project)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .kyjueShowProjectPicker)) { _ in
            projectPickerOpen = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .kyjueShowSection)) { note in
            if let target = note.object as? AppSection { section = target }
        }
        .onReceive(NotificationCenter.default.publisher(for: .kyjueNewProject)) { _ in
            showingNewProject = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .kyjueNewWorkItem)) { _ in
            if selectedProject != nil { showingNewWorkItem = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: .kyjueReportBug)) { _ in
            showingReportBug = true
        }
    }

    /// Count for the Needs You tab badge.
    private var needsYouCount: Int {
        guard let project = selectedProject else { return 0 }
        return AgentBoardRules.needsYou(WorkItem.visible(project.items)).count
    }

    /// Phone: the project picker is a sheet, because a popover would fight the sheet on the same flag.
    private var phoneProjectSwitcher: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button {
                projectPickerOpen = true
            } label: {
                Label(selectedProject?.name ?? "Projects", systemImage: "square.stack.3d.up")
            }
            .help("Switch project")
        }
    }

    private var tabLayout: some View {
        TabView {
            NavigationStack {
                sectionContent(.board)
                    .toolbar { phoneProjectSwitcher }
            }
            .tabItem { Label(AppSection.board.title, systemImage: AppSection.board.symbolName) }

            NavigationStack {
                sectionContent(.workItems)
                    .toolbar { phoneProjectSwitcher }
            }
            .tabItem { Label(AppSection.workItems.title, systemImage: AppSection.workItems.symbolName) }

            // iPhone only: who owns what, and what needs a person. Kept out of AppSection so the Mac menus are unchanged.
            NavigationStack {
                if let project = selectedProject {
                    AgentBoardView(project: project)
                        .toolbar { phoneProjectSwitcher }
                } else {
                    sectionContent(.home)
                }
            }
            .tabItem { Label("Agents", systemImage: "person.2.fill") }

            NavigationStack {
                if let project = selectedProject {
                    NeedsYouView(project: project)
                        .toolbar { phoneProjectSwitcher }
                } else {
                    sectionContent(.home)
                }
            }
            .tabItem { Label("Needs You", systemImage: "exclamationmark.bubble.fill") }
            .badge(needsYouCount)

        }
        .sheet(isPresented: $projectPickerOpen) {
            ProjectPicker(
                isPresented: $projectPickerOpen,
                selectedID: selectedProject?.id,
                onSelect: { select($0) },
                onNew: { showingNewProject = true }
            )
        }
    }

    // MARK: - Sidebar

    private var splitLayout: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            VStack(spacing: 0) {
                sidebarHeader
                sidebarList
            }
            .background(Appearance.background.ignoresSafeArea())
            .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 300)
        } detail: {
            NavigationStack {
                sectionContent(section)
                    .toolbar {
                        projectSwitcher
                        #if os(iOS)
                        // iPad: the gear lives in the detail toolbar, where the split view shows it.
                        ToolbarItem(placement: .topBarLeading) {
                            Button { showingSettings = true } label: {
                                Label("Settings", systemImage: "gearshape")
                            }
                            .help("Settings")
                        }
                        #endif
                    }
            }
        }
        #if os(iOS)
        // Portrait gives the content the full width; the sidebar comes back from the toolbar button.
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.size.width < proxy.size.height
        } action: { portrait in
            columnVisibility = portrait ? .detailOnly : .all
        }
        #endif
    }

    /// Project header: a larger, filled card so it reads as a different level from the navigation below.
    private var sidebarHeader: some View {
        HStack(spacing: 12) {
            AppLogo(size: 44, animated: AuthSession.shared.current?.logoAnimationEnabled ?? true)
            Text("Kyjue")
                .font(Appearance.base(.title3).bold())
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.appCardBackground)
        )
        .padding(.horizontal, 12)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    /// Same rows on Mac and iPad: navigation only, no section headings.
    private var sidebarList: some View {
        List(selection: Binding(get: { section }, set: { if let new = $0 { section = new } })) {
            sidebarRow(.home)
            sidebarRow(.board)
            sidebarRow(.workItems)
            sidebarRow(.timeline)
        }
        .listStyle(.sidebar)
    }

    private func sidebarRow(_ item: AppSection) -> some View {
        Label {
            Text(item.title)
                .font(Appearance.base(.body))
        } icon: {
            Image(systemName: item.symbolName)
                .font(Appearance.base(.caption).weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(item.tint.gradient)
                )
        }
        .padding(.vertical, 3)
        .tag(item)
    }

    @ViewBuilder
    private func sectionContent(_ section: AppSection) -> some View {
        if let project = selectedProject {
            switch section {
            case .home:
                HomeDashboardView(project: project)
            case .board:
                KanbanBoardView(project: project)
            case .workItems:
                WorkItemListView(project: project)
            case .epics:
                EpicsView(project: project)
            case .timeline:
                TimelineView(project: project)
            }
        } else {
            ContentUnavailableView {
                Label("No Projects", systemImage: "square.stack.3d.up")
            } description: {
                Text("Create a project to start planning.")
            } actions: {
                Button("New Project") { showingNewProject = true }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    @ToolbarContentBuilder
    private var projectSwitcher: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button {
                projectPickerOpen = true
            } label: {
                Label(selectedProject?.name ?? "Projects", systemImage: "square.stack.3d.up")
            }
            .help("Switch project (⌘K)")
            .accessibilityIdentifier("project-switcher")
            .popover(isPresented: $projectPickerOpen, arrowEdge: .bottom) {
                ProjectPicker(
                    isPresented: $projectPickerOpen,
                    selectedID: selectedProject?.id,
                    onSelect: { select($0) },
                    onNew: { openNewProjectAfterPicker = true }
                )
            }
            // A sheet requested while the popover is still closing is dropped, so New Project waits until it closes.
            .onChange(of: projectPickerOpen) { _, isOpen in
                if !isOpen && openNewProjectAfterPicker {
                    openNewProjectAfterPicker = false
                    showingNewProject = true
                }
            }
        }
    }

    /// Closes sprints whose end date has passed, so their unfinished work rolls forward.
    private func advanceSprints() {
        guard let project = selectedProject else { return }
        SprintService.advance(project, context: modelContext)
    }

    /// Makes a project current and records it in the signed-in account's recent list.
    private func select(_ project: Project) {
        selectedProjectID = project.id.uuidString
        ProjectRecents.record(project, for: AuthSession.shared.current, context: modelContext)
    }

}

/// Asks the main view to show the "add dependency" sheet for one item.
struct DependencyRequest: Identifiable {
    let id = UUID()
    let anchorID: UUID
    let direction: DependencyDirection
}
