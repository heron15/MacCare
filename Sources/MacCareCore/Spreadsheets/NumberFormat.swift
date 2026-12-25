// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Shows a number the way a spreadsheet does, from a code such as `#,##0.00` or `dd/mm/yyyy`.
struct NumberFormat: Hashable {
    static let general = NumberFormat("General")

    let code: String
    private let sections: [NumberFormatSection]

    init(_ code: String) {
        self.code = code
        sections = Self.split(code).map(NumberFormatSection.init)
    }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.code == rhs.code }
    func hash(into hasher: inout Hasher) { hasher.combine(code) }

    func text(_ value: Double, uses1904: Bool = false) -> String {
        guard value.isFinite else { return "" }
        let (section, showsMinus) = section(for: value)
        let body = section.text(abs(value), signed: value, uses1904: uses1904)
        return showsMinus && body.contains(where: { $0.isNumber && $0 != "0" }) ? "-" + body : body
    }

    /// Text cells can have a format too, such as `"ID "@`.
    func text(_ value: String) -> String {
        guard sections.count == 4 || sections.last?.tokens.contains(.text) == true, let section = sections.last else { return value }
        return section.tokens.map { token in
            switch token {
            case .text: value
            case let .literal(text): text
            default: ""
            }
        }.joined()
    }

    private func section(for value: Double) -> (NumberFormatSection, showsMinus: Bool) {
        if sections.contains(where: { $0.condition != nil }) {
            let match = sections.first { $0.condition?.matches(value) ?? true } ?? sections[sections.count - 1]
            return (match, value < 0)
        }
        if value < 0, sections.count > 1 { return (sections[1], false) }
        if value == 0, sections.count > 2 { return (sections[2], false) }
        return (sections[0], value < 0)
    }

    /// Splits at `;`, but not inside quotes or brackets.
    private static func split(_ code: String) -> [[Character]] {
        var parts: [[Character]] = [[]]
        var isQuoted = false, isEscaped = false
        for character in code {
            if character == ";", !isQuoted, !isEscaped { parts.append([]); continue }
            if character == "\"", !isEscaped { isQuoted.toggle() }
            isEscaped = character == "\\" && !isEscaped && !isQuoted
            parts[parts.count - 1].append(character)
        }
        return parts
    }
}

extension NumberFormat {
    /// The formats a file names only by number.
    static let builtIn: [Int: String] = [
        0: "General", 1: "0", 2: "0.00", 3: "#,##0", 4: "#,##0.00", 9: "0%", 10: "0.00%", 11: "0.00E+00", 14: "m/d/yyyy", 15: "d-mmm-yy", 16: "d-mmm",
        17: "mmm-yy", 18: "h:mm AM/PM", 19: "h:mm:ss AM/PM", 20: "h:mm", 21: "h:mm:ss", 22: "m/d/yyyy h:mm", 37: "#,##0;(#,##0)", 38: "#,##0;(#,##0)",
        39: "#,##0.00;(#,##0.00)", 40: "#,##0.00;(#,##0.00)", 41: "#,##0;(#,##0);\"-\"", 42: "\"$\"#,##0;(\"$\"#,##0);\"-\"", 43: "#,##0.00;(#,##0.00);\"-\"",
        44: "\"$\"#,##0.00;(\"$\"#,##0.00);\"-\"", 45: "mm:ss", 46: "[h]:mm:ss", 47: "mm:ss.0", 48: "##0.0E+0", 49: "@",
    ]
}

struct NumberFormatSection {
    enum Token: Equatable {
        case literal(String)
        /// `0`, `#` or `?`.
        case digit(Character)
        case point, comma, percent, text, general
        case exponent
        /// `y`, `m`, `d`, `h` or `s`, repeated.
        case date(Character, Int)
        /// `[h]`, `[m]` or `[s]`: all hours, not only up to 24.
        case elapsed(Character)
        case dayHalf(isShort: Bool)
    }

    struct Condition {
        let comparison: String
        let limit: Double

        func matches(_ value: Double) -> Bool {
            switch comparison {
            case "<": value < limit
            case "<=": value <= limit
            case ">": value > limit
            case ">=": value >= limit
            case "=": value == limit
            default: value != limit
            }
        }
    }

    private(set) var tokens: [Token] = []
    private(set) var condition: Condition?
    private let isDate: Bool

    init(_ code: [Character]) {
        var tokens: [Token] = []
        var condition: Condition?
        var index = 0
        func literal(_ text: String) {
            if case let .literal(before) = tokens.last { tokens[tokens.count - 1] = .literal(before + text) } else { tokens.append(.literal(text)) }
        }
        func matches(_ text: String) -> Bool { String(code[index...].prefix(text.count)).lowercased() == text }

        while index < code.count {
            let character = code[index]
            index += 1
            switch character {
            case "\"":
                let end = code[index...].firstIndex(of: "\"") ?? code.count
                literal(String(code[index..<end]))
                index = min(end + 1, code.count)
            case "\\":
                if index < code.count { literal(String(code[index])); index += 1 }
            case "_":
                // Room as wide as the next character.
                index += 1
                literal(" ")
            case "*": index += 1
            case "[":
                let end = code[index...].firstIndex(of: "]") ?? code.count
                let content = String(code[index..<end])
                index = min(end + 1, code.count)
                if let unit = content.lowercased().first, "hms".contains(unit), content.lowercased().allSatisfy({ $0 == unit }) {
                    tokens.append(.elapsed(unit))
                } else if content.hasPrefix("$") {
                    literal(String(content.dropFirst().prefix { $0 != "-" }))
                } else if let match = content.wholeMatch(of: /(<=|>=|<>|<|>|=)\s*(-?[0-9.]+)/), let limit = Double(match.2) {
                    condition = Condition(comparison: String(match.1), limit: limit)
                }
            case "0", "#", "?": tokens.append(.digit(character))
            case ".": tokens.append(.point)
            case ",": tokens.append(.comma)
            case "%": tokens.append(.percent)
            case "@": tokens.append(.text)
            case "E", "e":
                if index < code.count, code[index] == "+" || code[index] == "-" { index += 1; tokens.append(.exponent) } else { literal(String(character)) }
            default:
                index -= 1
                if matches("general") { tokens.append(.general); index += 7 }
                else if matches("am/pm") { tokens.append(.dayHalf(isShort: false)); index += 5 }
                else if matches("a/p") { tokens.append(.dayHalf(isShort: true)); index += 3 }
                else if let unit = character.lowercased().first, "ymdhs".contains(unit) {
                    let count = code[index...].prefix { $0.lowercased().first == unit }.count
                    tokens.append(.date(unit, count))
                    index += count
                } else { literal(String(character)); index += 1 }
            }
        }
        self.tokens = tokens
        self.condition = condition
        isDate = tokens.contains { switch $0 { case .date, .elapsed: true; default: false } }
    }

    func text(_ value: Double, signed: Double, uses1904: Bool) -> String {
        if isDate { return signed < 0 ? "" : date(signed, uses1904: uses1904) }
        if tokens.contains(.general) || tokens.contains(.text) {
            return tokens.map { token in
                switch token {
                case .general, .text: Self.general(value)
                case let .literal(text): text
                default: ""
                }
            }.joined()
        }
        guard tokens.contains(where: { if case .digit = $0 { true } else { false } }) else {
            return tokens.map { if case let .literal(text) = $0 { text } else if $0 == .percent { "%" } else { "" } }.joined()
        }
        return number(value)
    }

    /// Up to 11 digits, like a cell without a format, but whole numbers such as phone numbers stay complete.
    private static func general(_ value: Double) -> String {
        if value == value.rounded(), value < 1e15 { return String(Int64(value)) }
        return String(format: "%.10g", value)
    }

    // MARK: - Numbers

    private func number(_ value: Double) -> String {
        let exponentAt = tokens.firstIndex(of: .exponent) ?? tokens.count
        let pointAt = tokens[..<exponentAt].firstIndex(of: .point) ?? exponentAt
        func isDigit(_ token: Token) -> Bool { if case .digit = token { true } else { false } }
        guard let lastDigit = tokens[..<exponentAt].lastIndex(where: isDigit), let firstDigit = tokens[..<exponentAt].firstIndex(where: isDigit) else { return "" }

        let decimals = pointAt < exponentAt ? tokens[pointAt..<exponentAt].filter(isDigit) : []
        let whole = tokens[..<pointAt].filter(isDigit)
        // A comma between digits groups thousands. After the last digit each one divides by 1000.
        let lastWhole = tokens[..<pointAt].lastIndex(where: isDigit) ?? firstDigit
        let groups = tokens[..<pointAt].indices.contains { tokens[$0] == .comma && $0 > firstDigit && $0 < lastWhole }
        func commas(after index: Int) -> Int { tokens[(index + 1)..<exponentAt].prefix { $0 == .comma }.count }
        let divisions = commas(after: lastDigit) + (lastWhole == lastDigit ? 0 : commas(after: lastWhole))

        var value = value / pow(1000, Double(divisions)) * pow(100, Double(tokens.filter { $0 == .percent }.count))
        var exponent = 0
        if exponentAt < tokens.count, value > 0 {
            let step = max(whole.count, 1)
            exponent = Int(floor(log10(value)))
            exponent = step > 1 ? Int(floor(Double(exponent) / Double(step))) * step : exponent
            value /= pow(10, Double(exponent))
        }

        let parts = Self.rounded(value, places: decimals.count).split(separator: ".", omittingEmptySubsequences: false).map(Array.init)
        let digits = parts[0] == ["0"] ? [] : parts[0]
        var fraction = parts.count > 1 ? parts[1] : []

        // Whole digits fill the places from the right, and what is left goes to the first place.
        var filled: [String] = []
        var used = 0
        for (position, place) in whole.reversed().enumerated() {
            let isFirst = position == whole.count - 1
            var text: [Character] = []
            repeat {
                if used < digits.count { text.insert(digits[digits.count - 1 - used], at: 0) }
                else if place == .digit("0"), text.isEmpty { text.insert("0", at: 0) }
                else { break }
                used += 1
                if groups, used % 3 == 0, used < digits.count || (!isFirst && whole.reversed()[(position + 1)...].contains(.digit("0"))) { text.insert(",", at: 0) }
            } while isFirst
            filled.insert(String(text), at: 0)
        }

        var result = "", wholeIndex = 0, decimalIndex = 0
        // Optional places at the end disappear when they are 0.
        for place in decimals.reversed() where place != .digit("0") && fraction.last == "0" { fraction.removeLast() }
        for (index, token) in tokens.enumerated() {
            switch token {
            case .digit:
                if index > exponentAt { continue }
                if index < pointAt {
                    result += filled[wholeIndex]
                    wholeIndex += 1
                } else {
                    if decimalIndex < fraction.count { result.append(fraction[decimalIndex]) }
                    decimalIndex += 1
                }
            case .point:
                // Digits without a place before the point, such as `.00` for 12.5.
                if index == pointAt, whole.isEmpty { result += String(digits) }
                if index == pointAt { result += "." }
            case .percent: result += "%"
            case .exponent:
                let width = tokens[index...].filter(isDigit).count
                let number = String(abs(exponent))
                result += "E" + (exponent < 0 ? "-" : "+") + String(repeating: "0", count: max(0, width - number.count)) + number
            case let .literal(text):
                // Separators in front of the first digit, as in `##\,##\,##0` for a small number.
                let isLeading = index > firstDigit && index < lastWhole && filled[..<wholeIndex].allSatisfy(\.isEmpty)
                if !isLeading { result += text }
            default: break
            }
        }
        return result
    }

    /// Rounds halves away from zero as spreadsheets do, also for numbers such as 1.005 that are stored a little lower.
    private static func rounded(_ value: Double, places: Int) -> String {
        guard value < 1e15, var decimal = Decimal(string: String(format: "%.15g", value)) else { return String(format: "%.\(places)f", value) }
        var result = Decimal()
        NSDecimalRound(&result, &decimal, places, .plain)
        var parts = "\(result)".split(separator: ".").map(String.init)
        if parts.count == 1 { parts.append("") }
        return places == 0 ? parts[0] : parts[0] + "." + parts[1].padding(toLength: places, withPad: "0", startingAt: 0)
    }

    // MARK: - Dates

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    private static let days = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    private func date(_ value: Double, uses1904: Bool) -> String {
        // Later than the year 9999.
        guard value < 2_958_466 else { return "" }
        let hasFraction = tokens.contains(.point)
        let seconds = hasFraction ? value * 86_400 : (value * 86_400).rounded()
        // Day 1 is 1 January 1900. Excel counts a 29 February 1900 that never existed.
        let epoch = uses1904 ? -2_082_844_800.0 : value < 60 ? -2_209_075_200 : -2_209_161_600
        let parts = Self.calendar.dateComponents([.year, .month, .day, .weekday, .hour, .minute, .second], from: Date(timeIntervalSince1970: epoch + floor(seconds)))
        guard let year = parts.year, let month = parts.month, let day = parts.day, let weekday = parts.weekday,
              let hour = parts.hour, let minute = parts.minute, let second = parts.second else { return "" }
        let has12Hours = tokens.contains { if case .dayHalf = $0 { true } else { false } }
        func padded(_ number: Int, _ width: Int) -> String { String(repeating: "0", count: max(0, width - String(number).count)) + String(number) }

        var result = "", isFraction = false
        for (index, token) in tokens.enumerated() {
            switch token {
            case let .literal(text): result += text
            case .comma: result += ","
            case .point: result += "."; isFraction = true
            case .digit:
                guard isFraction else { continue }
                let place = tokens[..<index].reversed().prefix { if case .digit = $0 { true } else { false } }.count + 1
                result += String(Int(((seconds - floor(seconds)) * pow(10, Double(place))).rounded(.down)) % 10)
            case let .elapsed(unit):
                result += String(Int(seconds) / (unit == "h" ? 3600 : unit == "m" ? 60 : 1))
            case let .dayHalf(isShort): result += hour < 12 ? (isShort ? "A" : "AM") : (isShort ? "P" : "PM")
            case let .date(unit, count):
                switch unit {
                case "y": result += count <= 2 ? padded(year % 100, 2) : String(year)
                case "d":
                    let name = Self.days[weekday - 1]
                    result += count <= 2 ? padded(day, count) : count == 3 ? String(name.prefix(3)) : name
                case "h": result += padded(has12Hours ? (hour + 11) % 12 + 1 : hour, min(count, 2))
                case "s": result += padded(second, min(count, 2))
                default:
                    if count <= 2, isMinute(at: index) { result += padded(minute, count) } else {
                        let name = Self.months[month - 1]
                        result += count <= 2 ? padded(month, count) : count == 4 ? name : count == 5 ? String(name.prefix(1)) : String(name.prefix(3))
                    }
                }
            default: break
            }
        }
        return result
    }

    /// `m` means minutes right after hours and right before seconds.
    private func isMinute(at index: Int) -> Bool {
        func unit(_ tokens: some Sequence<Token>) -> Character? {
            for token in tokens { switch token { case let .date(unit, _), let .elapsed(unit): return unit; default: continue } }
            return nil
        }
        return unit(tokens[..<index].reversed()) == "h" || unit(tokens[(index + 1)...]) == "s"
    }
}
