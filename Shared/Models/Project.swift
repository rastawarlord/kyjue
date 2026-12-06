import Foundation
import SwiftData

@Model
final class Project {
    @Attribute(.unique) var id: UUID
    var name: String
    /// Uppercase 2–5 letter project code. Item keys no longer use it (they are 4 random characters).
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

    /// Item keys are exactly 4 characters from A-Z, a-z, 0-9 (owner decision, 2026-12-06).
    static let itemKeyAlphabet: [Character] = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
    static let itemKeyLength = 4

    /// A random item key from `itemKeyAlphabet`. Not checked for uniqueness; `allocateItemNumber` does that.
    static func randomItemKey() -> String {
        String((0..<itemKeyLength).map { _ in itemKeyAlphabet[Int.random(in: 0..<itemKeyAlphabet.count)] })
    }

    /// Reserves the next item number and returns both the numeric ID and a new item key.
    /// The key is unique within this project. Uniqueness ignores case, so "aB3d" and "AB3D" cannot both exist.
    func allocateItemNumber() -> (numericId: Int, itemKey: String) {
        let number = nextItemNumber
        nextItemNumber += 1
        let taken = Set(items.map { $0.itemKey.lowercased() })
        var candidate = Project.randomItemKey()
        while taken.contains(candidate.lowercased()) {
            candidate = Project.randomItemKey()
        }
        return (number, candidate)
    }

    /// Returns a new item key (e.g. "aB3d") and advances the counter.
    func generateNextKey() -> String {
        allocateItemNumber().itemKey
    }
}
