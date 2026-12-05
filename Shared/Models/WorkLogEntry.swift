import Foundation
import SwiftData

/// One block of time someone spent on a Task or Sub-task.
@Model
final class WorkLogEntry {
    @Attribute(.unique) var id: UUID
    var timeSpentSeconds: Int
    var note: String
    var author: String
    var loggedAt: Date
    var item: WorkItem?

    init(timeSpentSeconds: Int, note: String, author: String, loggedAt: Date = .now) {
        self.id = UUID()
        self.timeSpentSeconds = timeSpentSeconds
        self.note = note
        self.author = author
        self.loggedAt = loggedAt
    }
}
