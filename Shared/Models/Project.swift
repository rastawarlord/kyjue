import Foundation
import SwiftData

@Model
final class Project {
    @Attribute(.unique) var id: UUID
    var name: String
    /// Uppercase 2–5 letter prefix used in item keys, e.g. "KJU".
    var key: String
    var category: String
    var lead: String
    var projectDescription: String
    var nextItemNumber: Int
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \WorkItem.project)
    var items: [WorkItem] = []
    /// When on, a Change Request needs a named approver and that person's approval before Done.
    var requiresChangeRequestApproval: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \Sprint.project)
    var sprints: [Sprint] = []

    @Relationship(deleteRule: .cascade, inverse: \CustomFieldDefinition.project)
    var customFields: [CustomFieldDefinition] = []

    @Relationship(deleteRule: .cascade, inverse: \ProgramIncrement.project)
    var programIncrements: [ProgramIncrement] = []

    init(name: String, key: String, category: String = "Software", lead: String = "", projectDescription: String = "") {
        self.id = UUID()
        self.name = name
        self.key = Project.normalizedKey(key)
        self.category = category
        self.lead = lead
        self.projectDescription = projectDescription
        self.nextItemNumber = 1
        self.createdAt = .now
    }

    /// Strips non-letters, uppercases, and caps the length at 5.
    static func normalizedKey(_ raw: String) -> String {
        String(raw.uppercased().filter { $0.isASCII && $0.isLetter }.prefix(5))
    }

    static func isValidKey(_ key: String) -> Bool {
        (2...5).contains(key.count) && key.allSatisfy { $0 >= "A" && $0 <= "Z" }
    }

    /// Reserves the next item number and returns both the numeric ID and the item key.
    func allocateItemNumber() -> (numericId: Int, itemKey: String) {
        let number = nextItemNumber
        nextItemNumber += 1
        return (number, "\(key)-\(number)")
    }

    /// Returns the next item key (e.g. "KJU-7") and advances the counter.
    func generateNextKey() -> String {
        allocateItemNumber().itemKey
    }
}
