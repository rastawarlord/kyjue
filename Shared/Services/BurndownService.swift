import Foundation

/// One day on a sprint burndown: hours still open at the end of that day.
struct BurndownPoint: Identifiable, Equatable {
    let day: Date
    /// Hours still open on the ideal line (straight from the start total to zero).
    let ideal: Double
    /// Hours still open from the logs. Nil for days after today.
    let actual: Double?
    var id: Date { day }
}

/// Sprint burndown over Task and Sub-task hours. Shown to people only, never to AI agent accounts.
@MainActor
enum BurndownService {
    static func isVisible(to user: AppUser?) -> Bool {
        guard let user else { return false }
        return user.role != .agent
    }

    /// One point per day of the sprint. Actual uses the logs made by each day's end.
    /// Items moved into or out of the sprint are counted by their current sprint, since
    /// membership changes are not stored as history.
    static func points(for sprint: Sprint, now: Date = .now, calendar: Calendar = .current) -> [BurndownPoint] {
        let estimated = SprintService.countedItems(in: sprint.items).filter { WorkLogService.canLogTime(on: $0) && $0.originalEstimateSeconds != nil }
        let totalHours = estimated.reduce(0.0) { $0 + Double($1.originalEstimateSeconds ?? 0) / 3600 }
        let start = calendar.startOfDay(for: sprint.startDate)
        let lastDay = calendar.startOfDay(for: sprint.endDate.addingTimeInterval(-1))
        let dayCount = max(1, (calendar.dateComponents([.day], from: start, to: lastDay).day ?? 0))
        let today = calendar.startOfDay(for: now)

        var points: [BurndownPoint] = []
        var day = start
        for index in 0...dayCount {
            let endOfDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day
            let ideal = totalHours * Double(dayCount - index) / Double(dayCount)
            var actual: Double?
            if day <= today {
                let loggedHours = estimated.reduce(0.0) { sum, item in
                    sum + item.workLogs
                        .filter { $0.loggedAt < endOfDay }
                        .reduce(0.0) { $0 + Double($1.timeSpentSeconds) / 3600 }
                }
                actual = max(0, totalHours - loggedHours)
            }
            points.append(BurndownPoint(day: day, ideal: ideal, actual: actual))
            day = endOfDay
        }
        return points
    }
}
