import SwiftUI

/// Kyjue's own palette. Used for sidebar icons, charts, and dashboard accents.
enum KyjuePalette {
    static let blue = Color(red: 0.16, green: 0.42, blue: 0.93)
    static let cyan = Color(red: 0.13, green: 0.72, blue: 0.84)
    static let teal = Color(red: 0.10, green: 0.62, blue: 0.56)
    static let green = Color(red: 0.20, green: 0.68, blue: 0.38)
    static let amber = Color(red: 0.98, green: 0.72, blue: 0.10)
    static let orange = Color(red: 0.97, green: 0.46, blue: 0.20)
    static let red = Color(red: 0.90, green: 0.25, blue: 0.22)
    static let violet = Color(red: 0.49, green: 0.36, blue: 0.86)
    static let slate = Color(red: 0.50, green: 0.55, blue: 0.62)
    static let rose = Color(red: 0.86, green: 0.36, blue: 0.58)
}

extension WorkItemStatus {
    /// The status color shared by the Kanban board, Backlog, and Home chart.
    var tint: Color {
        switch self {
        case .todo: KyjuePalette.slate
        case .blocked: KyjuePalette.red
        case .inProgress: KyjuePalette.blue
        case .review: KyjuePalette.violet
        case .done: KyjuePalette.green
        case .obe: KyjuePalette.amber
        case .canceled: KyjuePalette.rose
        }
    }
}

extension WorkItemPriority {
    /// The priority color shared by the Kanban board cards and Backlog.
    var tint: Color {
        switch self {
        case .highest: KyjuePalette.red
        case .high: KyjuePalette.orange
        case .medium: KyjuePalette.amber
        case .low: KyjuePalette.cyan
        case .lowest: KyjuePalette.slate
        }
    }
}

extension View {
    /// Refuses an edit that would take a long text over the word limit. The text keeps its last valid value.
    func limitWords(_ text: Binding<String>) -> some View {
        onChange(of: text.wrappedValue) { old, new in
            if !WorkItemRules.fitsLongText(new) { text.wrappedValue = old }
        }
    }
}
