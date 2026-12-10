import XCTest
@testable import Kyjue

/// Ask an agent: question and reply text rules.
final class AgentQuestionRulesTests: XCTestCase {
    func testQuestionBodyAddressesTheNamedAgent() {
        XCTAssertEqual(AgentQuestionRules.questionBody("Is KJU-3 blocked?", agent: "kyjue-heartbeat"), "To @kyjue-heartbeat: Is KJU-3 blocked?")
    }

    func testQuestionBodyIsNilWhenTheQuestionIsBlank() {
        XCTAssertNil(AgentQuestionRules.questionBody("   \n ", agent: "kyjue-heartbeat"))
    }

    func testQuestionBodyIsNilWhenNoAgentIsNamed() {
        XCTAssertNil(AgentQuestionRules.questionBody("Is it blocked?", agent: " "))
    }

    func testReplyBodyKeepsTheAnswerText() {
        XCTAssertEqual(AgentQuestionRules.replyBody("  Blocked by KJU-6.  "), "Blocked by KJU-6.")
    }

    func testReplyBodyIsNilWhenTheAnswerIsBlank() {
        XCTAssertNil(AgentQuestionRules.replyBody(""))
    }

    func testIsQuestionIsTrueOnlyForAddressedComments() {
        let asked = ItemComment(body: "To @kyjue-heartbeat: status?", author: "You")
        let plain = ItemComment(body: "Looks good.", author: "You")
        XCTAssertTrue(AgentQuestionRules.isQuestion(asked))
        XCTAssertFalse(AgentQuestionRules.isQuestion(plain))
    }
}
