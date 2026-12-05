import Foundation
import SwiftData

/// Cadence rules. Sprints are 2 weeks. A program increment (PI) is 90 days.
/// The day a sprint closes is backlog grooming, and the next sprint starts the day after.
enum SprintCadence {
    static let sprintLengthDays = 14
    static let piLengthDays = 90
}

/// A 90-day planning window that holds up to six 2-week sprints.
@Model
final class ProgramIncrement {
    @Attribute(.unique) var id: UUID
    var name: String
    var startDate: Date
    /// Exclusive: the first day after the PI.
    var endDate: Date
    var project: Project?

    @Relationship(deleteRule: .nullify, inverse: \Sprint.program)
    var sprints: [Sprint] = []

    init(name: String, startDate: Date) {
        self.id = UUID()
        self.name = name
        self.startDate = startDate
        self.endDate = Calendar.current.date(byAdding: .day, value: SprintCadence.piLengthDays, to: startDate) ?? startDate
    }

    var orderedSprints: [Sprint] {
        sprints.sorted { $0.startDate < $1.startDate }
    }
}
