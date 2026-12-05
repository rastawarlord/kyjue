import Foundation

/// Evaluates plain arithmetic: numbers, + - * /, parentheses, and a leading minus.
/// It runs no code and reads no names, so a formula can only ever produce a number.
enum FormulaEvaluator {
    static func evaluate(_ expression: String) -> Double? {
        var parser = Parser(characters: Array(expression.filter { !$0.isWhitespace }))
        guard let value = parser.parseExpression(), parser.isAtEnd else { return nil }
        return value.isFinite ? value : nil
    }

    private struct Parser {
        let characters: [Character]
        var index = 0

        var isAtEnd: Bool { index == characters.count }

        private var current: Character? {
            index < characters.count ? characters[index] : nil
        }

        mutating func parseExpression() -> Double? {
            guard var value = parseTerm() else { return nil }
            while let op = current, op == "+" || op == "-" {
                index += 1
                guard let rhs = parseTerm() else { return nil }
                value = op == "+" ? value + rhs : value - rhs
            }
            return value
        }

        mutating func parseTerm() -> Double? {
            guard var value = parseFactor() else { return nil }
            while let op = current, op == "*" || op == "/" {
                index += 1
                guard let rhs = parseFactor() else { return nil }
                if op == "/" {
                    guard rhs != 0 else { return nil }
                    value /= rhs
                } else {
                    value *= rhs
                }
            }
            return value
        }

        mutating func parseFactor() -> Double? {
            if current == "-" {
                index += 1
                return parseFactor().map { -$0 }
            }
            if current == "(" {
                index += 1
                guard let value = parseExpression(), current == ")" else { return nil }
                index += 1
                return value
            }
            let start = index
            while let c = current, c.isASCII, c.isNumber || c == "." {
                index += 1
            }
            guard index > start else { return nil }
            return Double(String(characters[start..<index]))
        }
    }
}
