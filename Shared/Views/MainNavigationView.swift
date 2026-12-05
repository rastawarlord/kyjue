import SwiftUI
import SwiftData

enum AppSection: String, CaseIterable, Identifiable {
    case home, board, workItems, epics, timeline, admin

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Home"
        case .board: "Kanban Board"
        case .workItems: "Backlog"
        case .epics: "Epics"
        case .timeline: "Timeline"
        case .admin: "Admin"
        }
    }

    var symbolName: String {
        switch self {
        case .home: "house.fill"
        case .board: "rectangle.split.3x1.fill"
        case .workItems: "list.bullet.rectangle.fill"
        case .epics: "bolt.fill"
        case .timeline: "calendar.day.timeline.left"
        case .admin: "wrench.and.screwdriver.fill"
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
        case .admin: KyjuePalette.slate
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

    /// Mac and iPad always use the sidebar layout; iPhone uses tabs in compact width.
    private var usesSplitLayout: Bool {
        #if os(macOS)
        true
        #else
        sizeClass == .regular
        #endif
    }

    /// Applies an Item menu action to one work item of the selected project.
    private func handleItemCommand(_ command: ItemCommand) {
        guard let item = selectedProject?.items.first(where: { $0.id == command.itemID }) else { return }
        switch command.action {
        case .setStatus(let status):
            let moved = WorkItemService.changeStatus(of: item, to: status, context: modelContext)
            if !moved { blockedMessage = WorkItemRules.doneBlockedMessage(for: item) }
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
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                SettingsLink { Label("Settings", systemImage: "gearshape") }
                    .help("Settings")
            }
        }
        .alert("Can't move to Done", isPresented: Binding(
            get: { blockedMessage != nil },
            set: { if !$0 { blockedMessage = nil } }
        )) {
            Button("OK") { blockedMessage = nil }
        } message: {
            Text(blockedMessage ?? "")
        }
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
    }

    private var tabLayout: some View {
        TabView {
            NavigationStack {
                sectionContent(.board)
                    .toolbar { projectSwitcher }
            }
            .tabItem { Label(AppSection.board.title, systemImage: AppSection.board.symbolName) }

            NavigationStack {
                sectionContent(.workItems)
                    .toolbar { projectSwitcher }
            }
            .tabItem { Label(AppSection.workItems.title, systemImage: AppSection.workItems.symbolName) }

            NavigationStack {
                sectionContent(.epics)
                    .toolbar { projectSwitcher }
            }
            .tabItem { Label(AppSection.epics.title, systemImage: AppSection.epics.symbolName) }
        }
    }

    // MARK: - Sidebar

    private var splitLayout: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                sidebarHeader
                sidebarList
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 300)
        } detail: {
            NavigationStack {
                sectionContent(section)
                    .toolbar { projectSwitcher }
            }
        }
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

    private var sidebarList: some View {
        #if os(macOS)
        // Navigation only: no section headings. Epics stays reachable from the Go menu.
        List(selection: Binding(get: { section }, set: { if let new = $0 { section = new } })) {
            sidebarRow(.home)
            sidebarRow(.board)
            sidebarRow(.workItems)
            sidebarRow(.timeline)
            if isAdministrator {
                sidebarRow(.admin)
            }
        }
        .listStyle(.sidebar)
        #else
        List {
            ForEach(AppSection.allCases) { item in
                Button {
                    section = item
                } label: {
                    Label(item.title, systemImage: item.symbolName)
                }
            }
        }
        #endif
    }

    private func sidebarRow(_ item: AppSection) -> some View {
        Label {
            Text(item.title)
                .font(Appearance.base(.body))
        } icon: {
            Image(systemName: item.symbolName)
                .font(Appearance.system(size: 12, weight: .semibold))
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

    /// Only administrators see the Admin section.
    private var isAdministrator: Bool {
        AuthSession.shared.current?.role == .administrator
    }

    @ViewBuilder
    private func sectionContent(_ section: AppSection) -> some View {
        if section == .admin {
            if isAdministrator {
                AdminPanelView(project: selectedProject) {
                    selectedProjectID = projects.first { $0.id != selectedProject?.id }?.id.uuidString ?? ""
                    self.section = .home
                }
            } else {
                ContentUnavailableView("Administrators Only", systemImage: "lock", description: Text("Sign in as an administrator to use this panel."))
            }
        } else if let project = selectedProject {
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
            case .admin:
                EmptyView()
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
            .popover(isPresented: $projectPickerOpen, arrowEdge: .bottom) {
                ProjectPicker(
                    isPresented: $projectPickerOpen,
                    selectedID: selectedProject?.id,
                    onSelect: { select($0) },
                    onNew: { showingNewProject = true }
                )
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
