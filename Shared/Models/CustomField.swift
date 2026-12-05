import Foundation
import SwiftData

/// The custom field types from docs/fields-spec.md, section 8.
enum CustomFieldKind: String, Codable, CaseIterable, Identifiable, Sendable, CustomStringConvertible {
    case textLine, textMultiline, number, datePicker, dateTimePicker
    case selectSingle, selectMulti, selectCascading, radio, checkboxes, labels
    case url, userSingle, userMulti, groupSingle, groupMulti, projectSingle
    case versionSingle, versionMulti, assetObject, formula

    var id: String { rawValue }

    var description: String {
        switch self {
        case .textLine: "Text Field (single line)"
        case .textMultiline: "Text Field (multi-line / rich text paragraph)"
        case .number: "Number Field (integer or float)"
        case .datePicker: "Date Picker (YYYY-MM-DD)"
        case .dateTimePicker: "Date Time Picker (ISO timestamp)"
        case .selectSingle: "Select List (single choice dropdown)"
        case .selectMulti: "Select List (multiple choices)"
        case .selectCascading: "Select List (cascading parent -> child dropdown)"
        case .radio: "Radio Buttons (single selection)"
        case .checkboxes: "Checkboxes (multiple selection)"
        case .labels: "Labels (custom tag pool)"
        case .url: "URL Field (validated web link)"
        case .userSingle: "User Picker (single user)"
        case .userMulti: "User Picker (multiple users)"
        case .groupSingle: "Group Picker (single group)"
        case .groupMulti: "Group Picker (multiple groups)"
        case .projectSingle: "Project Picker (single project)"
        case .versionSingle: "Version Picker (single version)"
        case .versionMulti: "Version Picker (multiple versions)"
        case .assetObject: "Asset / Object Field (CMDB / external object reference)"
        case .formula: "Formula / Calculated Field (computed from other fields)"
        }
    }

    /// Kinds that choose from a list the owner writes, one option per line.
    var needsOptions: Bool {
        switch self {
        case .selectSingle, .selectMulti, .selectCascading, .radio, .checkboxes, .labels,
             .groupSingle, .groupMulti, .versionSingle, .versionMulti:
            true
        default:
            false
        }
    }

    /// Kinds that hold more than one value.
    var allowsMany: Bool {
        switch self {
        case .selectMulti, .checkboxes, .labels, .userMulti, .groupMulti, .versionMulti:
            true
        default:
            false
        }
    }

    /// Kinds whose value is computed, so people cannot type it.
    var isComputed: Bool { self == .formula }
}

/// A custom field the project owner defines. It appears on the work item types it names.
@Model
final class CustomFieldDefinition {
    @Attribute(.unique) var id: UUID
    var name: String
    var kindRaw: String
    /// One option per line. A cascading list uses "Parent > Child" on each line.
    var optionsText: String
    /// Work item types the field appears on, comma-separated. Empty means every type.
    var typesText: String
    /// For a formula: arithmetic over other number fields, written as {Field name}.
    var formulaText: String
    var position: Int
    var createdAt: Date
    var project: Project?

    @Relationship(deleteRule: .cascade, inverse: \CustomFieldValue.definition)
    var values: [CustomFieldValue] = []

    init(name: String, kind: CustomFieldKind, options: [String], types: [WorkItemType], formula: String, position: Int) {
        self.id = UUID()
        self.name = name
        self.kindRaw = kind.rawValue
        self.optionsText = options.joined(separator: "\n")
        self.typesText = types.map(\.rawValue).joined(separator: ",")
        self.formulaText = formula
        self.position = position
        self.createdAt = .now
    }

    var kind: CustomFieldKind {
        get { CustomFieldKind(rawValue: kindRaw) ?? .textLine }
        set { kindRaw = newValue.rawValue }
    }

    var options: [String] {
        optionsText.split(separator: "\n").map { String($0).trimmed }.filter { !$0.isEmpty }
    }

    var appliesTo: Set<WorkItemType> {
        Set(typesText.split(separator: ",").compactMap { WorkItemType(rawValue: String($0)) })
    }
}

/// The value of one custom field on one work item. Every kind stores its value as text:
/// numbers and dates as written, and multiple choices as one value per line.
@Model
final class CustomFieldValue {
    @Attribute(.unique) var id: UUID
    var text: String
    var definition: CustomFieldDefinition?
    var item: WorkItem?

    init(definition: CustomFieldDefinition, item: WorkItem, text: String) {
        self.id = UUID()
        self.definition = definition
        self.item = item
        self.text = text
    }
}
