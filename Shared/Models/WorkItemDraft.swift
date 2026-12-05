import Foundation

/// Type-specific values entered on the create form, before the work item exists.
struct WorkItemDraft: Sendable {
    var goal = ""
    var targetStart: Date?
    var targetEnd: Date?
    var environment = ""
    var userStory = ""
    var acceptanceCriteria = ""
    var storyPoints: Int?
    var hoursEstimate: Double?
    var stepsToReproduce = ""
    var expectedResult = ""
    var actualResult = ""
    var affectedVersion = ""
    var severity: BugSeverity?
    var changeReason = ""
    var changeImpact = ""
    var changeRisk = ""
    var rollbackPlan = ""
    var approver = ""
    var plannedDate: Date?
    var schedule = ""
    var inputsOutputs = ""
    var runbookLink = ""
}
