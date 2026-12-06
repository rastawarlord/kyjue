import XCTest
import SwiftData
@testable import Kyjue

@MainActor
final class WorkItemTests: XCTestCase {
    
    /// A fresh store and project for each test, built on the main actor.
    private func makeFixture() throws -> (ModelContext, Project) {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context)
        UserDefaults.standard.removeObject(forKey: "kyjue.currentUser")
        return (context, project)
    }

    // MARK: - Creation and numbering

    func testNewItemsGetSequentialNumbersAndFourCharacterKeysFromTheAgreedAlphabet() throws {
        let (context, project) = try makeFixture()
        let first = WorkItemService.createItem(in: project, type: .task, summary: "First", context: context)
        let second = WorkItemService.createItem(in: project, type: .bug, summary: "Second", context: context)
        XCTAssertEqual(first.numericId, 1)
        XCTAssertEqual(second.numericId, 2)
        for key in [first.itemKey, second.itemKey] {
            XCTAssertEqual(key.count, Project.itemKeyLength, "Item keys are exactly \(Project.itemKeyLength) characters.")
            XCTAssertTrue(key.allSatisfy { Project.itemKeyAlphabet.contains($0) }, "Item keys use only A-Z, a-z and 0-9.")
        }
        XCTAssertNotEqual(first.itemKey, second.itemKey, "Two items never share a key.")
    }

    func testCreatingAnItemRecordsACreatedEntryInTheActivityLog() throws {
        let (context, project) = try makeFixture()
        let item = WorkItemService.createItem(in: project, type: .task, summary: "Logged", context: context)
        XCTAssertEqual(item.activityLogs.map(\.field), ["Created"])
    }

    func testEveryItemTypeCanBeCreated() throws {
        let (context, project) = try makeFixture()
        for type in WorkItemType.allCases {
            let item = WorkItemService.createItem(in: project, type: type, summary: "Type \(type)", context: context)
            XCTAssertEqual(item.type, type)
        }
    }

    // MARK: - Field edits

    func testChangingAFieldToTheSameValueRecordsNothing() throws {
        let (context, project) = try makeFixture()
        let item = WorkItemService.createItem(in: project, type: .task, summary: "Same", context: context)
        let before = item.activityLogs.count
        WorkItemService.change(item, \.summary, to: "Same", field: "Summary", context: context)
        XCTAssertEqual(item.activityLogs.count, before)
    }

    func testChangingAFieldRecordsOldAndNewValues() throws {
        let (context, project) = try makeFixture()
        let item = WorkItemService.createItem(in: project, type: .task, summary: "Before", context: context)
        WorkItemService.change(item, \.summary, to: "After", field: "Summary", context: context)
        let entry = try XCTUnwrap(item.activityLogs.first { $0.field == "Summary" })
        XCTAssertEqual(entry.oldValue, "Before")
        XCTAssertEqual(entry.newValue, "After")
    }

    func testCurrentUserFallsBackToYouWhenNobodyIsSignedIn() throws {
        let (context, project) = try makeFixture()
        XCTAssertEqual(WorkItemService.currentUser, "You")
        UserDefaults.standard.set("  Riley  ", forKey: "kyjue.currentUser")
        XCTAssertEqual(WorkItemService.currentUser, "Riley")
    }

    // MARK: - Status and Done gating

    func testMovingAStoryToDoneIsRefusedUntilAcceptanceCriteriaAndCloseStatementExist() throws {
        let (context, project) = try makeFixture()
        let story = WorkItemService.createItem(in: project, type: .story, summary: "Story", context: context)
        XCTAssertFalse(WorkItemService.changeStatus(of: story, to: .done, context: context))
        XCTAssertEqual(story.status, .todo, "A refused move must change nothing.")

        WorkItemService.change(story, \.acceptanceCriteria, to: "Given a user, when they log in, then they see the dashboard", field: "Acceptance criteria", context: context)
        XCTAssertFalse(WorkItemService.changeStatus(of: story, to: .done, context: context), "Done also needs a close statement.")
        XCTAssertEqual(story.status, .todo)

        XCTAssertTrue(WorkItemService.setCloseStatement("Dashboard shipped and checked", of: story, context: context))
        XCTAssertTrue(WorkItemService.changeStatus(of: story, to: .done, context: context))
        XCTAssertEqual(story.status, .done)
        XCTAssertEqual(story.resolution, .done)
        XCTAssertNotNil(story.resolutionDate)
    }

    func testReopeningAnItemClearsResolutionAndDate() throws {
        let (context, project) = try makeFixture()
        let task = WorkItemService.createItem(in: project, type: .task, summary: "Task", context: context)
        XCTAssertTrue(WorkItemService.setCloseStatement("Shipped", of: task, context: context))
        XCTAssertTrue(WorkItemService.changeStatus(of: task, to: .done, context: context))
        XCTAssertNotNil(task.resolutionDate, "Done sets the resolution date before it is cleared.")
        WorkItemService.changeStatus(of: task, to: .inProgress, context: context)
        XCTAssertEqual(task.resolution, .none)
        XCTAssertNil(task.resolutionDate)
    }

    func testStatusChangeRecordsStatusAndResolutionEntries() throws {
        let (context, project) = try makeFixture()
        let task = WorkItemService.createItem(in: project, type: .task, summary: "Task", context: context)
        WorkItemService.changeStatus(of: task, to: .review, context: context)
        XCTAssertEqual(task.activityLogs.filter { $0.field == "Status" }.count, 1)
        XCTAssertEqual(task.activityLogs.filter { $0.field == "Resolution" }.count, 0, "Review does not change resolution.")
    }

    func testChangeRequestNeedsApproverAndApprovalBeforeDoneWhenProjectRequiresIt() throws {
        let (context, project) = try makeFixture()
        project.requiresChangeRequestApproval = true
        let change = WorkItemService.createItem(in: project, type: .changeRequest, summary: "Change", context: context)
        XCTAssertEqual(WorkItemRules.missingForDone(change), ["Close statement", "Approver", "Approval"])
        XCTAssertFalse(WorkItemService.changeStatus(of: change, to: .done, context: context))
    }

    func testChangeRequestNeedsNoApprovalWhenProjectDoesNotRequireIt() throws {
        let (context, project) = try makeFixture()
        let change = WorkItemService.createItem(in: project, type: .changeRequest, summary: "Change", context: context)
        XCTAssertTrue(WorkItemService.setCloseStatement("Change applied", of: change, context: context))
        XCTAssertTrue(WorkItemService.changeStatus(of: change, to: .done, context: context))
    }

    // MARK: - Approval

    func testOnlyTheNamedApproverCanApprove() throws {
        let (context, project) = try makeFixture()
        project.requiresChangeRequestApproval = true
        let change = WorkItemService.createItem(in: project, type: .changeRequest, summary: "Change", context: context)
        WorkItemService.setApprover("Dana", of: change, context: context)

        XCTAssertFalse(WorkItemService.approve(change, context: context), "The signed-in user is not Dana.")
        XCTAssertNil(change.approvedAt)

        UserDefaults.standard.set("Dana", forKey: "kyjue.currentUser")
        XCTAssertTrue(WorkItemService.approve(change, context: context))
        XCTAssertEqual(change.approvedBy, "Dana")
        XCTAssertNotNil(change.approvedAt)
        XCTAssertFalse(WorkItemService.approve(change, context: context), "A second approval is refused.")
    }

    func testChangingTheApproverClearsAnExistingApproval() throws {
        let (context, project) = try makeFixture()
        let change = WorkItemService.createItem(in: project, type: .changeRequest, summary: "Change", context: context)
        WorkItemService.setApprover("Dana", of: change, context: context)
        UserDefaults.standard.set("Dana", forKey: "kyjue.currentUser")
        XCTAssertTrue(WorkItemService.approve(change, context: context))

        WorkItemService.setApprover("Lee", of: change, context: context)
        XCTAssertNil(change.approvedAt)
        XCTAssertEqual(change.approvedBy, "")
        XCTAssertTrue(change.activityLogs.contains { $0.field == "Approval" && $0.newValue == "Cleared" })
    }

    // MARK: - Parent and comments

    func testSubtaskCanBeAttachedToAStoryAndDetachedAgain() throws {
        let (context, project) = try makeFixture()
        let story = WorkItemService.createItem(in: project, type: .story, summary: "Parent", context: context)
        let subtask = WorkItemService.createItem(in: project, type: .subtask, summary: "Child", context: context)
        WorkItemService.setParent(story, of: subtask, context: context)
        XCTAssertEqual(subtask.parent?.id, story.id)
        WorkItemService.setParent(nil, of: subtask, context: context)
        XCTAssertNil(subtask.parent)
    }

    func testCommentsAreStoredWithTheirAuthor() throws {
        let (context, project) = try makeFixture()
        let item = WorkItemService.createItem(in: project, type: .task, summary: "Talk", context: context)
        WorkItemService.addComment("Looks good", to: item, context: context)
        XCTAssertEqual(item.comments.count, 1)
        XCTAssertEqual(item.comments.first?.body, "Looks good")
        XCTAssertEqual(item.comments.first?.author, "You")
    }

    // MARK: - Work item rules

    func testStoryNeedsAcceptanceCriteriaToBeCreated() throws {
        let (context, project) = try makeFixture()
        XCTAssertEqual(WorkItemRules.missingForCreate(type: .story, acceptanceCriteria: "   ", parent: nil), ["Acceptance criteria"])
        XCTAssertTrue(WorkItemRules.missingForCreate(type: .story, acceptanceCriteria: "Done when", parent: nil).isEmpty)
    }

    func testSubtaskNeedsAcceptanceCriteriaAndAStoryOrTaskParentToBeCreated() throws {
        let (context, project) = try makeFixture()
        let bug = WorkItemService.createItem(in: project, type: .bug, summary: "Bug", context: context)
        let story = WorkItemService.createItem(in: project, type: .story, summary: "Story", context: context)
        let task = WorkItemService.createItem(in: project, type: .task, summary: "Task", context: context)
        XCTAssertEqual(WorkItemRules.missingForCreate(type: .subtask, acceptanceCriteria: "", parent: nil), ["Acceptance criteria", "Parent Story or Task"])
        XCTAssertEqual(WorkItemRules.missingForCreate(type: .subtask, acceptanceCriteria: "", parent: bug), ["Acceptance criteria", "Parent Story or Task"])
        XCTAssertEqual(WorkItemRules.missingForCreate(type: .subtask, acceptanceCriteria: "", parent: story), ["Acceptance criteria"])
        XCTAssertEqual(WorkItemRules.missingForCreate(type: .subtask, acceptanceCriteria: "", parent: task), ["Acceptance criteria"])
    }

    func testLongTextFitsUpToFifteenThousandWordsAndTwoHundredThousandCharacters() throws {
        let (context, project) = try makeFixture()
        XCTAssertTrue(WorkItemRules.fitsLongText(String(repeating: "a ", count: 15_000)), "15,000 words is the limit.")
        XCTAssertFalse(WorkItemRules.fitsLongText(String(repeating: "a ", count: 15_001)), "15,001 words is over the limit.")
        XCTAssertTrue(WorkItemRules.fitsLongText(String(repeating: "a", count: 200_000)), "200,000 characters is the cap.")
        XCTAssertFalse(WorkItemRules.fitsLongText(String(repeating: "a", count: 200_001)), "200,001 characters is over the cap.")
    }

    func testDoneBlockedMessageNamesTheItemAndBothMissingFieldsForAStory() throws {
        let (context, project) = try makeFixture()
        let story = WorkItemService.createItem(in: project, type: .story, summary: "Story", context: context)
        XCTAssertEqual(WorkItemRules.doneBlockedMessage(for: story), "\(story.itemKey) can't move to Done yet. Add: Acceptance criteria, Close statement.")
    }

    func testEpicChildTypesAreTheAgreedFive() throws {
        let (context, project) = try makeFixture()
        XCTAssertEqual(WorkItemRules.epicChildTypes, [.story, .task, .bug, .changeRequest, .job])
        XCTAssertEqual(WorkItemRules.subtaskParentTypes, [.story, .task])
    }
}
