// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Works out what was typed, such as `12 * (3 + 4)` or `15% * 200`.
/// It reads the text itself and never runs it as code.
public enum Calculator {
    private static let longestInput = 120
    private static let deepestNesting = 40

    /// Nil when the text is not a calculation. A plain number is not one, so `3000` can still find a port.
    public static func result(of text: String) -> Double? {
        guard text.count <= longestInput else { return nil }
        var parser = Parser(text)
        guard let value = try? parser.calculation(), parser.hasCalculated, value.isFinite else { return nil }
        return value
    }

    /// Without separators, so it can be pasted into code.
    public static func plain(_ value: Double) -> String {
        if value == value.rounded(), abs(value) < 1e15 { return String(Int64(value)) }
        return value.formatted(.number.precision(.significantDigits(1...12)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }

    public static func readable(_ value: Double) -> String {
        value.formatted(.number.precision(.significantDigits(1...12)).locale(Locale(identifier: "en_US")))
    }

    private struct NotACalculation: Error {}

    private struct Parser {
        private let characters: [Character]
        private var position = 0
        private var depth = 0
        /// A number alone is not a calculation.
        private(set) var hasCalculated = false

        init(_ text: String) {
            characters = Array(text.lowercased().filter { !$0.isWhitespace })
        }

        mutating func calculation() throws -> Double {
            let value = try sum()
            guard position == characters.count else { throw NotACalculation() }
            return value
        }

        private var next: Character? { position < characters.count ? characters[position] : nil }

        private mutating func take(_ options: String) -> Character? {
            guard let next, options.contains(next) else { return nil }
            position += 1
            return next
        }

        private mutating func sum() throws -> Double {
            var value = try product()
            while let sign = take("+-") {
                let other = try product()
                value = sign == "+" ? value + other : value - other
                hasCalculated = true
            }
            return value
        }

        private mutating func product() throws -> Double {
            var value = try power()
            while let sign = take("*/x×÷") {
                let other = try power()
                if sign == "/" || sign == "÷" {
                    guard other != 0 else { throw NotACalculation() }
                    value /= other
                } else {
                    value *= other
                }
                hasCalculated = true
            }
            return value
        }

        private mutating func power() throws -> Double {
            let base = try signed()
            guard take("^") != nil else { return base }
            hasCalculated = true
            return pow(base, try power())
        }

        private mutating func signed() throws -> Double {
            if take("-") != nil { return -(try signed()) }
            if take("+") != nil { return try signed() }
            var value = try single()
            while take("%") != nil {
                value /= 100
                hasCalculated = true
            }
            return value
        }

        private mutating func single() throws -> Double {
            if take("(") != nil { return try inBrackets() }
            if let next, next.isLetter { return try named() }
            return try number()
        }

        /// The opening bracket was already read.
        private mutating func inBrackets() throws -> Double {
            depth += 1
            defer { depth -= 1 }
            guard depth <= Calculator.deepestNesting else { throw NotACalculation() }
            let value = try sum()
            guard take(")") != nil else { throw NotACalculation() }
            return value
        }

        private mutating func number() throws -> Double {
            var digits = ""
            while let next, next.isASCII, next.isNumber || next == "." || next == "," {
                // A comma only separates thousands, as in 1,200.
                if next != "," { digits.append(next) }
                position += 1
            }
            guard let value = Double(digits) else { throw NotACalculation() }
            return value
        }

        private mutating func named() throws -> Double {
            var name = ""
            while let next, next.isLetter {
                name.append(next)
                position += 1
            }
            if name == "pi" || name == "π" { return .pi }
            guard take("(") != nil else { throw NotACalculation() }
            let value = try inBrackets()
            hasCalculated = true
            switch name {
            case "sqrt": return value.squareRoot()
            case "abs": return abs(value)
            case "round": return value.rounded()
            case "floor": return value.rounded(.down)
            case "ceil": return value.rounded(.up)
            case "sin": return sin(value)
            case "cos": return cos(value)
            case "tan": return tan(value)
            case "log": return log10(value)
            case "ln": return log(value)
            default: throw NotACalculation()
            }
        }
    }
}
