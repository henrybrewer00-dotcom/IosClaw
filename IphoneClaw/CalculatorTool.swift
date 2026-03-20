import Foundation

struct CalculatorTool: IntegrationTool {
    let name = "Calculator"

    func canHandle(_ input: String) -> Bool {
        let lower = input.lowercased()
        let keywords = ["calculate", "math", "what is", "how much is", "convert", "plus", "minus", "times", "divided by"]
        let hasOperator = lower.contains(where: { "+-*/".contains($0) }) && lower.rangeOfCharacter(from: .decimalDigits) != nil
        return keywords.contains(where: { lower.contains($0) }) || hasOperator
    }

    func execute(_ input: String) async throws -> String {
        let expression = extractExpression(from: input)
        guard !expression.isEmpty else {
            return "I couldn't find a math expression. Try something like 'calculate 2 + 2'."
        }

        // Sanitize and evaluate
        let sanitized = sanitizeExpression(expression)
        let nsExpression = NSExpression(format: sanitized)
        if let result = nsExpression.expressionValue(with: nil, context: nil) as? NSNumber {
            let doubleVal = result.doubleValue
            if doubleVal == doubleVal.rounded() && abs(doubleVal) < 1e15 {
                return "\(sanitized) = \(Int(doubleVal))"
            } else {
                return "\(sanitized) = \(doubleVal)"
            }
        }

        return "Couldn't evaluate '\(sanitized)'. Make sure it's a valid math expression."
    }

    private func extractExpression(from input: String) -> String {
        var text = input.lowercased()
        let removals = ["calculate", "what is", "how much is", "compute", "evaluate", "math", "?"]
        for r in removals {
            text = text.replacingOccurrences(of: r, with: "")
        }
        // Replace word operators
        text = text.replacingOccurrences(of: " plus ", with: " + ")
        text = text.replacingOccurrences(of: " minus ", with: " - ")
        text = text.replacingOccurrences(of: " times ", with: " * ")
        text = text.replacingOccurrences(of: " divided by ", with: " / ")
        text = text.replacingOccurrences(of: " x ", with: " * ")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func sanitizeExpression(_ expr: String) -> String {
        // Keep only digits, operators, parentheses, dots, spaces
        let allowed = CharacterSet(charactersIn: "0123456789+-*/().% ")
        return String(expr.unicodeScalars.filter { allowed.contains($0) })
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
