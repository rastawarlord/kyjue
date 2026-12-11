import XCTest
@testable import Kyjue

/// The formula evaluator's arithmetic and refusals, and the custom field validator's accept and reject rules.
@MainActor
final class FormulaAndCustomFieldRulesTests: XCTestCase {
    func testFormulaFollowsMultiplicationBeforeAdditionAndHonoursParentheses() {
        XCTAssertEqual(FormulaEvaluator.evaluate("2+3*4"), 14)
        XCTAssertEqual(FormulaEvaluator.evaluate("(2+3)*4"), 20)
        XCTAssertEqual(FormulaEvaluator.evaluate("-5+2"), -3)
        XCTAssertEqual(FormulaEvaluator.evaluate("2*-3"), -6)
        XCTAssertEqual(FormulaEvaluator.evaluate("1/4"), 0.25)
    }

    func testFormulaRefusesDivisionByZeroTrailingGarbageAndIncompleteInput() {
        XCTAssertNil(FormulaEvaluator.evaluate("1/0"))
        XCTAssertNil(FormulaEvaluator.evaluate("2+3x"))
        XCTAssertNil(FormulaEvaluator.evaluate("2+"))
        XCTAssertNil(FormulaEvaluator.evaluate("(2+3"))
    }

    func testNumberFieldRejectsTextButAcceptsDecimals() {
        let size = CustomFieldDefinition(name: "Size", kind: .number, options: [], types: [], formula: "", position: 0)
        XCTAssertEqual(CustomFieldService.validate("abc", for: size), "Enter a number.")
        XCTAssertNil(CustomFieldService.validate("3.5", for: size))
        XCTAssertNil(CustomFieldService.validate("", for: size))
    }

    func testUrlFieldAcceptsOnlyHttpAndHttpsAddresses() {
        let link = CustomFieldDefinition(name: "Link", kind: .url, options: [], types: [], formula: "", position: 0)
        XCTAssertNil(CustomFieldService.validate("https://example.com", for: link))
        XCTAssertNotNil(CustomFieldService.validate("ftp://example.com", for: link))
    }

    func testSingleChoiceFieldAcceptsOnlyListedOptions() {
        let priority = CustomFieldDefinition(name: "Tier", kind: .selectSingle, options: ["Low", "High"], types: [], formula: "", position: 0)
        XCTAssertNil(CustomFieldService.validate("High", for: priority))
        XCTAssertEqual(CustomFieldService.validate("Medium", for: priority), "Choose one of the listed options.")
    }
}
