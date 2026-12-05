import Foundation

/// Menu commands and other app-wide actions post these; the main view listens for them.
extension Notification.Name {
    static let kyjueShowSection = Notification.Name("kyjue.showSection")
    static let kyjueNewProject = Notification.Name("kyjue.newProject")
    static let kyjueNewWorkItem = Notification.Name("kyjue.newWorkItem")
    /// Object: the project's UUID.
    static let kyjueSelectProject = Notification.Name("kyjue.selectProject")
    static let kyjueSignOut = Notification.Name("kyjue.signOut")
    /// Opens the project dropdown (Project > Find Project…).
    static let kyjueShowProjectPicker = Notification.Name("kyjue.showProjectPicker")
    /// Object: an `ItemCommand`.
    static let kyjueItemCommand = Notification.Name("kyjue.itemCommand")
}

/// UserDefaults keys for view settings that the View menu also changes.
enum KyjueSettingsKey {
    static let timelineScale = "kyjue.timelineScale"
    static let rememberMe = "kyjue.rememberMe"
    static let lastUsername = "kyjue.lastUsername"
    static let swimlaneGrouping = "kyjue.swimlaneGrouping"
    static let boardWidthStyle = "kyjue.boardWidthStyle"
    static let boardTitle = "kyjue.boardTitle"
    static let selectedProjectID = "kyjue.selectedProjectID"
    static let appearance = "kyjue.appearance"
    /// Home → Recent Activity title: size in points, and color as "#RRGGBB".
    static let homeActivityTitleSize = "kyjue.home.activityTitleSize"
    static let homeActivityTitleColor = "kyjue.home.activityTitleColor"
}

/// An action from the Item menu, applied to one work item by the main view.
struct ItemCommand {
    enum Action {
        case setStatus(WorkItemStatus)
        case addBlocker
        case addBlocked
    }

    let itemID: UUID
    let action: Action
}
