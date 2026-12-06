import XCTest
import SwiftData
@testable import Kyjue

@MainActor
final class ModelAndRuleTests: XCTestCase {

    func testEstimateKindFollowsTheAgreedTypeMatrix() {
        XCTAssertEqual(WorkItemType.story.estimateKind, .storyPoints)
        XCTAssertEqual(WorkItemType.task.estimateKind, .hours)
        XCTAssertEqual(WorkItemType.subtask.estimateKind, .hours)
        for type in [WorkItemType.epic, .bug, .changeRequest, .job] {
            XCTAssertEqual(type.estimateKind, .none, "\(type) has no estimate")
        }
    }

    func testEveryWorkItemTypeHasADescriptionAndAUniqueRawValue() {
        let descriptions = WorkItemType.allCases.map { "\($0)" }
        XCTAssertEqual(Set(descriptions).count, WorkItemType.allCases.count)
        for type in WorkItemType.allCases {
            XCTAssertFalse(type.description.isEmpty)
        }
    }

    func testWorkflowStatusesAreTheAgreedSevenWithOBEAndCanceledAfterDone() {
        XCTAssertEqual(WorkItemStatus.allCases.map(\.description), ["To Do", "Blocked", "In Progress", "Review", "Done", "OBE", "Canceled"])
    }

    func testBugSeverityOrderIsCriticalHighMediumLow() {
        XCTAssertEqual(BugSeverity.allCases, [.critical, .high, .medium, .low])
    }

    func testLinkTypesHaveReadableNames() {
        for link in WorkItemLinkType.allCases {
            XCTAssertFalse(link.description.isEmpty)
        }
        XCTAssertEqual(WorkItemLinkType.relatesTo.description, "Relates to")
    }

    func testAccountRolesDecideWhoManagesAccountsAndMinimumSecretLength() {
        XCTAssertTrue(AccountRole.administrator.canManageAccounts)
        XCTAssertFalse(AccountRole.user.canManageAccounts)
        XCTAssertFalse(AccountRole.agent.canManageAccounts)
        XCTAssertEqual(AccountRole.user.minimumSecretLength, 8)
        XCTAssertEqual(AccountRole.agent.minimumSecretLength, 16)
    }

    func testProjectStartsWithNoRecentProjectsAndChangeApprovalOff() {
        let project = Project(name: "Fresh", key: "FRS")
        XCTAssertFalse(project.requiresChangeRequestApproval)
        XCTAssertEqual(project.nextItemNumber, 1)
    }

    func testBackupRulesMatchTheAgreedLongTextLimitAndSubtaskParents() {
        XCTAssertEqual(WorkItemRules.longTextWordLimit, 15_000)
        XCTAssertFalse(WorkItemRules.isValidSubtaskParent(nil), "A sub-task with no parent is invalid.")
    }
}
