import SwiftUI

/// The macOS menu bar: File, Go, and the standard system menus.
struct KyjueMacCommands: Commands {
    @FocusedValue(\.projectMenu) private var projectMenu: ProjectMenuState?
    @FocusedValue(\.selectedItem) private var selectedItem: ItemRef?

    var body: some Commands {
        CommandGroup(after: .appSettings) {
            Button("Sign Out") {
                NotificationCenter.default.post(name: .kyjueSignOut, object: nil)
            }
            .disabled(AuthSession.shared.current == nil)
        }

        CommandGroup(after: .help) {
            // Works with or without an open project; the sheet asks for one when none is open.
            Button("Report a Bug…") {
                NotificationCenter.default.post(name: .kyjueReportBug, object: nil)
            }
            .disabled(AuthSession.shared.current == nil)
        }

        CommandGroup(replacing: .newItem) {
            Button("New Project…") {
                NotificationCenter.default.post(name: .kyjueNewProject, object: nil)
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])

            Button("New Work Item") {
                NotificationCenter.default.post(name: .kyjueNewWorkItem, object: nil)
            }
            .keyboardShortcut("n", modifiers: .command)
        }

        CommandGroup(after: .sidebar) {
            Menu("Timeline Scale") {
                ForEach(TimelineScale.allCases) { scale in
                    Button(scale.label) {
                        UserDefaults.standard.set(scale.rawValue, forKey: KyjueSettingsKey.timelineScale)
                    }
                }
            }
            Menu("Swimlanes") {
                ForEach(SwimlaneGrouping.allCases) { grouping in
                    Button("By \(grouping.label)") {
                        UserDefaults.standard.set(grouping.rawValue, forKey: KyjueSettingsKey.swimlaneGrouping)
                    }
                }
            }
            Divider()
        }

        CommandMenu("Item") {
            Button("Mark Done") { sendItem(.setStatus(.done)) }
                .keyboardShortcut("d", modifiers: [.command, .shift])
                .disabled(selectedItem == nil)
            Button("Move to To Do") { sendItem(.setStatus(.todo)) }
                .disabled(selectedItem == nil)
            Button("Move to Blocked") { sendItem(.setStatus(.blocked)) }
                .keyboardShortcut("b", modifiers: [.command, .shift])
                .disabled(selectedItem == nil)
            Button("Move to In Progress") { sendItem(.setStatus(.inProgress)) }
                .keyboardShortcut("i", modifiers: [.command, .shift])
                .disabled(selectedItem == nil)
            Button("Move to Review") { sendItem(.setStatus(.review)) }
                .disabled(selectedItem == nil)
            Divider()
            Button("Add Blocker…") { sendItem(.addBlocker) }
                .keyboardShortcut("b", modifiers: [.command, .option])
                .disabled(selectedItem == nil)
            Button("Add Blocked Item…") { sendItem(.addBlocked) }
                .disabled(selectedItem == nil)
        }

        CommandMenu("Project") {
            Button("Find Project…") {
                NotificationCenter.default.post(name: .kyjueShowProjectPicker, object: nil)
            }
            .keyboardShortcut("k", modifiers: .command)

            Divider()

            if let projectMenu, !projectMenu.projects.isEmpty {
                Section("Recent") {
                    ForEach(projectMenu.projects, id: \.id) { ref in
                        Button {
                            NotificationCenter.default.post(name: .kyjueSelectProject, object: ref.id)
                        } label: {
                            Label("\(ref.name)  (\(ref.key))", systemImage: projectMenu.selectedID == ref.id ? "checkmark" : "square.stack")
                        }
                    }
                }
            } else {
                Text("No recent projects")
            }
        }

        CommandMenu("Go") {
            ForEach(Array(AppSection.allCases.enumerated()), id: \.element) { index, section in
                Button(section.title) {
                    NotificationCenter.default.post(name: .kyjueShowSection, object: section)
                }
                .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
        }
    }

    private func sendItem(_ action: ItemCommand.Action) {
        guard let selectedItem else { return }
        NotificationCenter.default.post(
            name: .kyjueItemCommand,
            object: ItemCommand(itemID: selectedItem.id, action: action)
        )
    }
}
