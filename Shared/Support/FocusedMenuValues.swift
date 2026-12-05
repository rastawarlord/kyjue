import SwiftUI

/// Lightweight, comparable snapshots the menu bar reads through focused values.
struct ProjectRef: Equatable {
    let id: UUID
    let name: String
    let key: String
}

struct ProjectMenuState: Equatable {
    let projects: [ProjectRef]
    let selectedID: UUID?
}

struct ItemRef: Equatable {
    let id: UUID
    let itemKey: String
    let summary: String
    let status: WorkItemStatus
}

extension FocusedValues {
    /// Published by the main view: the project list and which one is selected.
    @Entry var projectMenu: ProjectMenuState? = nil
    /// Published by the item the user is currently viewing or has selected.
    @Entry var selectedItem: ItemRef? = nil
}
