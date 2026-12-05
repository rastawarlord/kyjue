import SwiftUI
import SwiftData

enum AppSection: String, CaseIterable, Identifiable {
    case board, workItems, epics

    var id: String { rawValue }

    var title: String {
        switch self {
        case .board: "Board"
        case .workItems: "Work Items"
        case .epics: "Epics"
        }
    }

    var symbolName: String {
        switch self {
        case .board: "rectangle.3.group"
        case .workItems: "list.bullet.rectangle"
        case .epics: "bolt.fill"
        }
    }
}

/// iPhone: TabView with a NavigationStack per tab. iPad (regular width): NavigationSplitView.
struct MainNavigationView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Query(sort: \Project.name) private var projects: [Project]
    @AppStorage("kyjue.selectedProjectID") private var selectedProjectID = ""
    @State private var section: AppSection = .board
    @State private var showingNewProject = false

    private var selectedProject: Project? {
        projects.first { $0.id.uuidString == selectedProjectID } ?? projects.first
    }

    var body: some View {
        Group {
            if sizeClass == .regular {
                splitLayout
            } else {
                tabLayout
            }
        }
        .sheet(isPresented: $showingNewProject) {
            CreateProjectSheet { project in
                selectedProjectID = project.id.uuidString
            }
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

    private var splitLayout: some View {
        NavigationSplitView {
            List {
                ForEach(AppSection.allCases) { item in
                    Button {
                        section = item
                    } label: {
                        Label(item.title, systemImage: item.symbolName)
                            .foregroundStyle(section == item ? Color.accentColor : Color.primary)
                    }
                    .listRowBackground(section == item ? Color.accentColor.opacity(0.12) : nil)
                }
            }
            .navigationTitle("Kyjue")
        } detail: {
            NavigationStack {
                sectionContent(section)
                    .toolbar { projectSwitcher }
            }
        }
    }

    @ViewBuilder
    private func sectionContent(_ section: AppSection) -> some View {
        if let project = selectedProject {
            switch section {
            case .board:
                KanbanBoardView(project: project)
            case .workItems:
                WorkItemListView(project: project)
            case .epics:
                EpicsView(project: project)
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
        ToolbarItem(placement: .topBarLeading) {
            Menu {
                ForEach(projects) { project in
                    Button {
                        selectedProjectID = project.id.uuidString
                    } label: {
                        Label(project.name, systemImage: project.id == selectedProject?.id ? "checkmark" : "square.stack")
                    }
                }
                Divider()
                Button("New Project", systemImage: "plus") {
                    showingNewProject = true
                }
            } label: {
                Label(selectedProject?.name ?? "Projects", systemImage: "square.stack.3d.up")
            }
        }
    }
}
