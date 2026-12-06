import SwiftUI
import SwiftData

/// Shows and edits the custom fields that apply to a work item's type.
struct CustomFieldsSection: View {
    let item: WorkItem

    var body: some View {
        let fields = CustomFieldService.fields(for: item)
        if !fields.isEmpty {
            Section("Custom Fields") {
                ForEach(fields) { definition in
                    CustomFieldRow(definition: definition, item: item)
                }
            }
        }
    }
}

/// One custom field on one item. The editor depends on the field's kind.
private struct CustomFieldRow: View {
    @Environment(\.modelContext) private var modelContext
    let definition: CustomFieldDefinition
    let item: WorkItem

    @State private var draft = ""
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            editor
            if let problem {
                Text(problem)
                    .font(.caption)
                    .foregroundStyle(KyjuePalette.red)
            }
        }
        .onAppear { draft = CustomFieldService.text(of: definition, on: item) }
    }

    @ViewBuilder
    private var editor: some View {
        switch definition.kind {
        case .formula:
            LabeledContent(definition.name, value: formulaText)
        case .selectSingle, .radio, .groupSingle, .versionSingle, .selectCascading:
            Picker(definition.name, selection: Binding(
                get: { CustomFieldService.text(of: definition, on: item) },
                set: { commit($0) }
            )) {
                Text("None").tag("")
                ForEach(definition.options, id: \.self) { Text($0).tag($0) }
            }
        case .selectMulti, .checkboxes, .labels, .groupMulti, .versionMulti:
            VStack(alignment: .leading, spacing: 4) {
                Text(definition.name).font(.callout)
                ForEach(definition.options, id: \.self) { option in
                    Toggle(option, isOn: Binding(
                        get: { CustomFieldService.choices(of: definition, on: item).contains(option) },
                        set: { toggle(option, on: $0) }
                    ))
                }
            }
        case .textMultiline:
            VStack(alignment: .leading, spacing: 4) {
                Text(definition.name).font(.callout)
                TextEditor(text: $draft)
                    .frame(minHeight: 60)
                Button("Save") { commit(draft) }
                    .controlSize(.small)
            }
        default:
            HStack {
                TextField(definition.name, text: $draft, prompt: Text(placeholder))
                    .onSubmit { commit(draft) }
                Button("Save") { commit(draft) }
                    .controlSize(.small)
            }
        }
    }

    private var placeholder: String {
        switch definition.kind {
        case .number: "Number"
        case .datePicker: "YYYY-MM-DD"
        case .dateTimePicker: "YYYY-MM-DDTHH:MM"
        case .url: "https://"
        case .userSingle, .userMulti: "Name of the person"
        default: ""
        }
    }

    private var formulaText: String {
        guard let value = CustomFieldService.formulaResult(for: definition, on: item) else { return "Not available" }
        return value.formatted(.number.precision(.fractionLength(0...4)))
    }

    private func commit(_ raw: String) {
        problem = CustomFieldService.set(raw, for: definition, on: item, context: modelContext)
        if problem == nil {
            draft = CustomFieldService.text(of: definition, on: item)
        }
    }

    /// Adds or removes one choice, keeping the owner's option order.
    private func toggle(_ option: String, on: Bool) {
        var chosen = Set(CustomFieldService.choices(of: definition, on: item))
        if on { chosen.insert(option) } else { chosen.remove(option) }
        commit(definition.options.filter { chosen.contains($0) }.joined(separator: "\n"))
    }
}

/// Lets a project owner define custom fields and choose which work item types they appear on.
struct CustomFieldsManagerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let project: Project

    @State private var name = ""
    @State private var kind: CustomFieldKind = .textLine
    @State private var optionsText = ""
    @State private var formula = ""
    @State private var types: Set<WorkItemType> = []
    @State private var problem: String?
    @State private var pendingDeletion: CustomFieldDefinition?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Custom Fields: \(project.name)")
                    .font(.title3.bold())
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }

            Form {
                Section("Existing fields") {
                    if project.customFields.isEmpty {
                        Text("No custom fields yet.").foregroundStyle(.secondary)
                    }
                    ForEach(project.customFields.sorted { $0.position < $1.position }) { definition in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(definition.name)
                                Text(appliesText(definition))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(definition.kind.description)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Button(role: .destructive) {
                                pendingDeletion = definition
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }

                Section("New field") {
                    TextField("Name", text: $name)
                    Picker("Type", selection: $kind) {
                        ForEach(CustomFieldKind.allCases) { Text($0.description).tag($0) }
                    }
                    if kind.needsOptions {
                        VStack(alignment: .leading) {
                            Text("Options, one per line")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            TextEditor(text: $optionsText)
                                .frame(minHeight: 60)
                            if kind == .selectCascading {
                                Text("Write each option as Parent > Child.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    if kind == .formula {
                        TextField("Formula, e.g. {Cost} * 2", text: $formula)
                        Text("Formulas use + - * / and parentheses, with other Number fields named in braces.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Show on work item types (none selected means every type)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        ForEach(WorkItemType.allCases) { type in
                            Toggle(type.description, isOn: Binding(
                                get: { types.contains(type) },
                                set: { on in
                                    if on { types.insert(type) } else { types.remove(type) }
                                }
                            ))
                        }
                    }
                    if let problem {
                        Text(problem).foregroundStyle(KyjuePalette.red)
                    }
                    Button("Add Field") { addField() }
                        .disabled(name.trimmed.isEmpty)
                }
            }
            .formStyle(.grouped)
        }
        .padding(24)
        .frame(minWidth: 560, minHeight: 620)
        .alert("Delete \(pendingDeletion?.name ?? "this field")?", isPresented: Binding(
            get: { pendingDeletion != nil },
            set: { if !$0 { pendingDeletion = nil } }
        )) {
            Button("Delete", role: .destructive) {
                if let pendingDeletion {
                    CustomFieldService.delete(pendingDeletion, context: modelContext)
                }
                pendingDeletion = nil
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(deleteMessage)
        }
    }

    /// Names how many items lose a value when the pending field is deleted.
    private var deleteMessage: String {
        guard let pendingDeletion else { return "" }
        let count = CustomFieldService.itemCount(holdingValuesOf: pendingDeletion)
        let holders: String
        if count == 0 {
            holders = "No work items hold a value for this field."
        } else if count == 1 {
            holders = "1 work item holds a value for this field."
        } else {
            holders = "\(count) work items hold a value for this field."
        }
        return "\(holders) Deleting the field also deletes those values. This cannot be undone."
    }

    private func appliesText(_ definition: CustomFieldDefinition) -> String {
        let names = definition.appliesTo.map(\.description).sorted()
        return names.isEmpty ? "All work item types" : names.joined(separator: ", ")
    }

    private func addField() {
        problem = CustomFieldService.create(
            name: name,
            kind: kind,
            optionsText: optionsText,
            types: Array(types),
            formula: formula,
            in: project,
            context: modelContext
        )
        guard problem == nil else { return }
        name = ""
        optionsText = ""
        formula = ""
        types = []
    }
}
