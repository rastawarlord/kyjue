import Foundation
import SwiftData

enum SprintState: String, Codable, CaseIterable, Sendable, CustomStringConvertible {
    case future, active, closed

    var description: String {
        switch self {
        case .future: "Future"
        case .active: "Active"
        case .closed: "Closed"
        }
    }
}

/// A time-boxed iteration. Kyjue's default sprint is two weeks.
@Model
final class Sprint {
    @Attribute(.unique) var id: UUID
    var name: String
    var goal: String
    var startDate: Date
    var endDate: Date
    /// When the sprint was closed. Nil for sprints closed before this field existed; retention then uses endDate.
    var closedAt: Date?
    var state: SprintState
    var project: Project?
    var program: ProgramIncrement?

    @Relationship(deleteRule: .nullify, inverse: \WorkItem.sprint)
    var items: [WorkItem] = []

    init(name: String, startDate: Date, lengthDays: Int = 14) {
        self.id = UUID()
        self.name = name
        self.goal = ""
        self.startDate = startDate
        self.endDate = Calendar.current.date(byAdding: .day, value: lengthDays, to: startDate) ?? startDate
        self.state = .active
    }

    var daysRemaining: Int {
        max(0, Calendar.current.dateComponents([.day], from: .now, to: endDate).day ?? 0)
    }

    var totalLengthDays: Int {
        max(1, Calendar.current.dateComponents([.day], from: startDate, to: endDate).day ?? 1)
    }

    /// Fraction of the sprint's calendar time that has passed, from 0 to 1.
    var elapsedFraction: Double {
        let elapsed = Calendar.current.dateComponents([.day], from: startDate, to: .now).day ?? 0
        return min(1, max(0, Double(elapsed) / Double(totalLengthDays)))
    }
}
