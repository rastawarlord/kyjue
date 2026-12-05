import Foundation
import SwiftData

@Model
final class ItemComment {
    @Attribute(.unique) var id: UUID
    var body: String
    var author: String
    var createdAt: Date
    var item: WorkItem?

    init(body: String, author: String) {
        self.id = UUID()
        self.body = body
        self.author = author
        self.createdAt = .now
    }
}

/// One recorded field change on a work item.
@Model
final class ActivityLog {
    @Attribute(.unique) var id: UUID
    var field: String
    var oldValue: String
    var newValue: String
    var author: String
    var timestamp: Date
    var item: WorkItem?

    init(field: String, oldValue: String, newValue: String, author: String) {
        self.id = UUID()
        self.field = field
        self.oldValue = oldValue
        self.newValue = newValue
        self.author = author
        self.timestamp = .now
    }
}

extension ActivityLog {
    /// Human-readable sentence, e.g. "Ada created KJU-3" or "Ada changed Status".
    var sentence: String {
        field == "Created" ? "\(author) created \(newValue)" : "\(author) changed \(field)"
    }
}
