import Foundation
import SwiftData

/// Custom fields: defining them on a project, validating values, saving them on work items,
/// and calculating formula fields.
@MainActor
enum CustomFieldService {
    /// Fields that apply to a work item type in a project, in the owner's order.
    static func fields(for type: WorkItemType, in project: Project) -> [CustomFieldDefinition] {
        project.customFields
            .filter { $0.appliesTo.isEmpty || $0.appliesTo.contains(type) }
            .sorted { $0.position < $1.position }
    }

    static func fields(for item: WorkItem) -> [CustomFieldDefinition] {
        guard let project = item.project else { return [] }
        return fields(for: item.type, in: project)
    }

    static func text(of definition: CustomFieldDefinition, on item: WorkItem) -> String {
        item.customFieldValues.first { $0.definition?.id == definition.id }?.text ?? ""
    }

    /// The chosen values of a multi-choice field.
    static func choices(of definition: CustomFieldDefinition, on item: WorkItem) -> [String] {
        text(of: definition, on: item).split(separator: "\n").map(String.init)
    }

    /// The problem with a value, or nil when it is allowed. An empty value is always allowed and clears the field.
    static func validate(_ raw: String, for definition: CustomFieldDefinition) -> String? {
        let value = raw.trimmed
        guard !value.isEmpty else { return nil }
        let options = definition.options
        switch definition.kind {
        case .textLine, .textMultiline, .assetObject, .userSingle, .userMulti, .projectSingle:
            return nil
        case .number:
            guard let number = Double(value), number.isFinite else { return "Enter a number." }
            return nil
        case .datePicker:
            return parseDate(value, format: "yyyy-MM-dd") == nil ? "Use the date form YYYY-MM-DD." : nil
        case .dateTimePicker:
            return parseDate(value, format: "yyyy-MM-dd'T'HH:mm") == nil ? "Use the form YYYY-MM-DDTHH:MM." : nil
        case .url:
            guard let url = URL(string: value), let scheme = url.scheme?.lowercased(),
                  ["http", "https"].contains(scheme), url.host != nil else {
                return "Enter a web address that starts with http:// or https://."
            }
            return nil
        case .selectSingle, .radio, .groupSingle, .versionSingle, .selectCascading:
            return options.contains(value) ? nil : "Choose one of the listed options."
        case .selectMulti, .checkboxes, .labels, .groupMulti, .versionMulti:
            let chosen = normalized(value, for: definition).split(separator: "\n").map(String.init)
            return chosen.allSatisfy { options.contains($0) } ? nil : "Choose only listed options."
        case .formula:
            return "Formulas are calculated, not typed."
        }
    }

    /// Saves a value on an item, or clears it when empty. Returns the problem when the value is not allowed.
    @discardableResult
    static func set(_ raw: String, for definition: CustomFieldDefinition, on item: WorkItem,
                    context: ModelContext, now: Date = .now) -> String? {
        if let problem = validate(raw, for: definition) { return problem }
        let value = normalized(raw, for: definition)
        let old = text(of: definition, on: item)
        guard value != old else { return nil }

        if let existing = item.customFieldValues.first(where: { $0.definition?.id == definition.id }) {
            if value.isEmpty {
                context.delete(existing)
            } else {
                existing.text = value
            }
        } else if !value.isEmpty {
            context.insert(CustomFieldValue(definition: definition, item: item, text: value))
        }
        item.updatedAt = now
        WorkItemService.record(field: definition.name, from: display(old), to: display(value), on: item, context: context)
        return nil
    }

    /// Adds a field to a project. Returns the problem when the field cannot be created.
    @discardableResult
    static func create(name rawName: String, kind: CustomFieldKind, optionsText: String, types: [WorkItemType],
                       formula: String, in project: Project, context: ModelContext) -> String? {
        let name = rawName.trimmed
        guard !name.isEmpty else { return "Give the field a name." }
        guard !project.customFields.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            return "A field named \(name) already exists in this project."
        }
        let options = optionsText.split(whereSeparator: \.isNewline).map { String($0).trimmed }.filter { !$0.isEmpty }
        if kind.needsOptions && options.isEmpty {
            return "Add at least one option, one per line."
        }
        if kind == .selectCascading && !options.allSatisfy({ $0.contains(">") }) {
            return "Write each cascading option as Parent > Child."
        }
        if kind == .formula && formula.trimmed.isEmpty {
            return "Write the formula, for example {Story cost} * 2."
        }
        let position = (project.customFields.map(\.position).max() ?? 0) + 1
        let definition = CustomFieldDefinition(
            name: name, kind: kind, options: options, types: types,
            formula: formula.trimmed, position: position
        )
        context.insert(definition)
        definition.project = project
        return nil
    }

    /// How many work items hold a value for a field. Those values are removed with the field.
    static func itemCount(holdingValuesOf definition: CustomFieldDefinition) -> Int {
        Set(definition.values.compactMap { $0.item?.id }).count
    }

    /// Removes a field and every value saved for it.
    static func delete(_ definition: CustomFieldDefinition, context: ModelContext) {
        context.delete(definition)
    }

    /// The result of a formula field, or nil when a referenced number is missing or the formula is invalid.
    static func formulaResult(for definition: CustomFieldDefinition, on item: WorkItem) -> Double? {
        guard definition.kind == .formula, let project = item.project else { return nil }
        var expression = definition.formulaText
        for other in project.customFields where other.kind == .number {
            let token = "{\(other.name)}"
            guard expression.contains(token) else { continue }
            guard let number = Double(text(of: other, on: item)) else { return nil }
            expression = expression.replacingOccurrences(of: token, with: String(format: "%.12f", number))
        }
        guard !expression.contains("{") else { return nil }
        return FormulaEvaluator.evaluate(expression)
    }

    /// Text for the screen: "None" for an empty value, and one line per choice joined by commas.
    static func display(_ value: String) -> String {
        value.isEmpty ? "None" : value.replacingOccurrences(of: "\n", with: ", ")
    }

    static func parseDate(_ value: String, format: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = format
        return formatter.date(from: value)
    }

    /// Trims a value, and for multi-choice fields keeps one non-empty choice per line.
    static func normalized(_ raw: String, for definition: CustomFieldDefinition) -> String {
        let value = raw.trimmed
        guard definition.kind.allowsMany else { return value }
        return value
            .split(whereSeparator: \.isNewline)
            .map { String($0).trimmed }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}
