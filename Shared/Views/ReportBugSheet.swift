import SwiftUI
import SwiftData

/// Help > Report a Bug. Creates a Bug in the project's Backlog (no sprint), with the recent log attached.
/// When no project is selected, the sheet shows a project picker over `projects` (the same list as the project picker).
struct ReportBugSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    /// Every project the user can see, in the same order as the project picker.
    let projects: [Project]

    @State private var chosenProject: Project?
    @State private var summary = ""
    @State private var steps = ""
    @State private var expected = ""
    @State private var errorText: String?

    /// How many log lines are copied into the description.
    static let logLineCount = 200

    /// `project` is the open project. Pass nil when no project is selected, and the sheet asks for one.
    init(project: Project?, projects: [Project]) {
        self.projects = projects
        _chosenProject = State(initialValue: project)
    }

    private var acceptanceCriteria: String {
        "Resolved when: \(expected.trimmed)"
    }

    /// A project, a summary and an expected result are needed. Acceptance criteria are built from the expected result.
    private var canCreate: Bool {
        chosenProject != nil
            && !summary.trimmed.isEmpty
            && !expected.trimmed.isEmpty
            && WorkItemRules.missingForCreate(type: .bug, acceptanceCriteria: acceptanceCriteria, parent: nil).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                if projects.isEmpty {
                    Section {
                        Label("There are no projects yet. Create a project first, then report the bug.", systemImage: "square.stack.3d.up")
                            .foregroundStyle(.secondary)
                    }
                } else if chosenProject == nil {
                    Section {
                        Picker("Project", selection: $chosenProject) {
                            Text("Choose a project").tag(nil as Project?)
                            ForEach(projects) { project in
                                Text("\(project.name)  (\(project.key))").tag(project as Project?)
                            }
                        }
                    } footer: {
                        Text("No project is open. The bug goes to the Backlog of the project you choose.")
                    }
                }

                Section("Summary") {
                    TextField("What went wrong", text: $summary)
                }

                Section("Steps to reproduce") {
                    TextEditor(text: $steps)
                        .frame(minHeight: 100)
                }

                Section("Expected result") {
                    TextEditor(text: $expected)
                        .frame(minHeight: 80)
                }

                Section {
                    Text(acceptanceCriteria)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Acceptance criteria (added automatically)")
                } footer: {
                    Text("The last \(Self.logLineCount) lines of the Kyjue log are copied into the description. The ticket goes to the Backlog.")
                }

                if let errorText {
                    Section {
                        Label(errorText, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                    }
                }
            }
            .frame(minWidth: 560, minHeight: 520)
            .navigationTitle("Report a Bug")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { create() }
                        .disabled(!canCreate)
                }
            }
        }
    }

    /// The description: steps, expected result, and a copy of the recent log lines.
    private func buildDescription(logLines: [String]) -> String {
        let stepsText = steps.trimmed.isEmpty ? "Not given." : steps.trimmed
        return """
        ## Steps to reproduce

        \(stepsText)

        ## Expected result

        \(expected.trimmed)

        ## Recent log

        Copied from the Kyjue log (~/Library/Logs/Kyjue/kyjue.log), last \(logLines.count) lines:

        ```
        \(logLines.joined(separator: "\n"))
        ```
        """
    }

    private func create() {
        guard let project = chosenProject else {
            errorText = "Choose a project first."
            return
        }
        let logLines = DiagnosticsLog.shared.recentLines(Self.logLineCount)
        let description = buildDescription(logLines: logLines)
        guard WorkItemRules.fitsLongText(description) else {
            errorText = "The bug report is too long for one ticket. Shorten the steps or expected result."
            return
        }

        var draft = WorkItemDraft()
        draft.acceptanceCriteria = acceptanceCriteria
        draft.stepsToReproduce = steps.trimmed
        draft.expectedResult = expected.trimmed

        guard let created = WorkItemService.createItemIfValid(
            in: project,
            type: .bug,
            summary: summary.trimmed,
            details: description,
            draft: draft,
            context: modelContext
        ) else {
            errorText = "The bug could not be created. Check the required fields."
            return
        }
        DiagnosticsLog.shared.info("bug", "Reported bug \(created.itemKey) from Help > Report a Bug")
        dismiss()
    }
}
