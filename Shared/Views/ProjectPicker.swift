import SwiftUI
import SwiftData

/// Project dropdown: search, the three most recent projects, every project, and New Project.
/// It stays fast with thousands of projects because rows are built lazily and only filtered on demand.
struct ProjectPicker: View {
    @Query(sort: \Project.name) private var projects: [Project]
    @Binding var isPresented: Bool
    let selectedID: UUID?
    let onSelect: (Project) -> Void
    let onNew: () -> Void

    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var recent: [Project] {
        ProjectRecents.projects(for: AuthSession.shared.current, among: projects)
    }

    private var matches: [Project] {
        guard !trimmedQuery.isEmpty else { return projects }
        return projects.filter {
            $0.name.localizedCaseInsensitiveContains(trimmedQuery)
                || $0.key.localizedCaseInsensitiveContains(trimmedQuery)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            searchField
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if trimmedQuery.isEmpty {
                        if !recent.isEmpty {
                            sectionHeader("Recent")
                            ForEach(recent) { row(for: $0) }
                        }
                        sectionHeader("All Projects · \(projects.count)")
                        ForEach(projects) { row(for: $0) }
                    } else {
                        sectionHeader("Results · \(matches.count)")
                        if matches.isEmpty {
                            emptyResults
                        } else {
                            ForEach(matches) { row(for: $0) }
                        }
                    }
                }
                .padding(8)
            }
            Divider()
            footer
        }
        .frame(width: 360, height: 440)
        .onAppear { searchFocused = true }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Find a project", text: $query)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .onSubmit { if let first = matches.first { select(first) } }
                .accessibilityLabel("Find a project")
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(12)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(Appearance.base(.caption).bold())
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(for project: Project) -> some View {
        let isSelected = project.id == selectedID
        return Button { select(project) } label: {
            HStack(spacing: 10) {
                Text(project.key)
                    .font(Appearance.base(.caption).bold().monospaced())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.secondary.opacity(0.15)))
                Text(project.name)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(KyjuePalette.blue)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isSelected ? KyjuePalette.blue.opacity(0.12) : Color.clear)
        )
        .accessibilityLabel("\(project.name), key \(project.key)")
        .accessibilityIdentifier("project-row-\(project.key)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var emptyResults: some View {
        VStack(spacing: 6) {
            Text("No projects match “\(trimmedQuery)”")
                .font(Appearance.base(.callout))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private var footer: some View {
        Button {
            isPresented = false
            onNew()
        } label: {
            Label("New Project…", systemImage: "plus")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .contentShape(Rectangle())
                .accessibilityIdentifier("project-picker-new")
        }
        .buttonStyle(.plain)
    }

    private func select(_ project: Project) {
        onSelect(project)
        isPresented = false
    }
}
