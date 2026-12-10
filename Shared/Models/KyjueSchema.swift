import SwiftData

/// The one list of SwiftData models every app uses. The iPhone and Watch apps once listed only some
/// models, which fails at launch because WorkItem relates to the rest.
enum KyjueSchema {
    static let models: [any PersistentModel.Type] = [
        Project.self, WorkItem.self, ItemComment.self, ActivityLog.self, WorkItemLink.self,
        WorkLogEntry.self, CustomFieldDefinition.self, CustomFieldValue.self,
        Sprint.self, ProgramIncrement.self, AppUser.self
    ]

    static func makeContainer() throws -> ModelContainer {
        #if DEBUG
        if UITestMode.isEnabled {
            return try ModelContainer(
                for: Schema(models),
                configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
            )
        }
        #endif
        return try ModelContainer(for: Schema(models))
    }
}
