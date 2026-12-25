// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// JSON that keeps the order of keys and the exact spelling of numbers, which `JSONSerialization` loses.
public indirect enum JSONValue: Equatable, Sendable {
    public struct Member: Equatable, Sendable {
        let key: String
        let value: JSONValue
    }

    case object([Member])
    case array([JSONValue])
    case string(String)
    case number(String)
    case bool(Bool)
    case null

    public init(parsing text: String) throws {
        var parser = JSONParser(bytes: Array(text.utf8))
        self = try parser.parse()
    }

    public enum Style: Sendable, CaseIterable { case twoSpaces, fourSpaces, tabs, compact }

    public func text(style: Style = .twoSpaces, sortsKeys: Bool = false) -> String {
        let indent: String? = switch style {
        case .twoSpaces: "  "
        case .fourSpaces: "    "
        case .tabs: "\t"
        case .compact: nil
        }
        var output = ""
        write(to: &output, indent: indent, depth: 0, sortsKeys: sortsKeys)
        return output
    }

    private func write(to output: inout String, indent: String?, depth: Int, sortsKeys: Bool) {
        func list<T>(_ open: String, _ items: [T], _ close: String, write: (T) -> Void) {
            guard !items.isEmpty else { return output += open + close }
            output += open
            for (index, item) in items.enumerated() {
                if index > 0 { output += "," }
                if let indent { output += "\n" + String(repeating: indent, count: depth + 1) }
                write(item)
            }
            if let indent { output += "\n" + String(repeating: indent, count: depth) }
            output += close
        }

        switch self {
        case let .object(members):
            list("{", sortsKeys ? members.sorted { $0.key < $1.key } : members, "}") { member in
                output += Self.quoted(member.key) + (indent == nil ? ":" : ": ")
                member.value.write(to: &output, indent: indent, depth: depth + 1, sortsKeys: sortsKeys)
            }
        case let .array(values):
            list("[", values, "]") { $0.write(to: &output, indent: indent, depth: depth + 1, sortsKeys: sortsKeys) }
        case let .string(value): output += Self.quoted(value)
        case let .number(value): output += value
        case let .bool(value): output += value ? "true" : "false"
        case .null: output += "null"
        }
    }

    static func quoted(_ text: String) -> String {
        var result = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": result += "\\\""
            case "\\": result += "\\\\"
            case "\n": result += "\\n"
            case "\r": result += "\\r"
            case "\t": result += "\\t"
            case _ where scalar.value < 0x20: result += String(format: "\\u%04x", scalar.value)
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result + "\""
    }
}

public struct JSONParseError: LocalizedError, Equatable {
    public let message: String
    public let line: Int
    public let column: Int

    public var errorDescription: String? { "Line \(line), column \(column): \(message)" }
}

private struct JSONParser {
    /// Far more than real data has, and small enough for the stack of a background thread.
    private static let maximumDepth = 128

    let bytes: [UInt8]
    private var index = 0
    private var depth = 0

    init(bytes: [UInt8]) { self.bytes = bytes }

    mutating func parse() throws -> JSONValue {
        let value = try parseValue()
        skipSpace()
        if index < bytes.count { throw error("There is something after the end of the JSON.") }
        return value
    }

    private mutating func parseValue() throws -> JSONValue {
        skipSpace()
        guard let byte = current else { throw error("The JSON ends too early.") }
        switch byte {
        case UInt8(ascii: "{"): return try nested { try $0.parseObject() }
        case UInt8(ascii: "["): return try nested { try $0.parseArray() }
        case UInt8(ascii: "\""): return .string(try parseString())
        case UInt8(ascii: "-"), UInt8(ascii: "0")...UInt8(ascii: "9"): return .number(try parseNumber())
        default:
            if take(word: "true") { return .bool(true) }
            if take(word: "false") { return .bool(false) }
            if take(word: "null") { return .null }
            throw error("A value is expected here. Text needs double quotes.")
        }
    }

    private mutating func nested(_ parse: (inout Self) throws -> JSONValue) throws -> JSONValue {
        depth += 1
        defer { depth -= 1 }
        guard depth <= Self.maximumDepth else { throw error("The JSON is nested too deeply.") }
        return try parse(&self)
    }

    private mutating func parseObject() throws -> JSONValue {
        index += 1
        var members: [JSONValue.Member] = []
        skipSpace()
        if take("}") { return .object(members) }
        while true {
            skipSpace()
            guard current == UInt8(ascii: "\"") else {
                throw error(members.isEmpty ? "A key in double quotes is expected here." : "A key in double quotes is expected here. Remove the last comma if the list ends.")
            }
            let key = try parseString()
            skipSpace()
            guard take(":") else { throw error("A colon is missing after “\(key)”.") }
            members.append(.init(key: key, value: try parseValue()))
            skipSpace()
            if take("}") { return .object(members) }
            guard take(",") else { throw error("A comma or } is expected here.") }
        }
    }

    private mutating func parseArray() throws -> JSONValue {
        index += 1
        var values: [JSONValue] = []
        skipSpace()
        if take("]") { return .array(values) }
        while true {
            values.append(try parseValue())
            skipSpace()
            if take("]") { return .array(values) }
            guard take(",") else { throw error("A comma or ] is expected here.") }
        }
    }

    private mutating func parseString() throws -> String {
        index += 1
        var units: [UInt8] = []
        while let byte = current {
            index += 1
            switch byte {
            case UInt8(ascii: "\""): return String(decoding: units, as: UTF8.self)
            case UInt8(ascii: "\\"): units += Array(String(try parseEscape()).utf8)
            case 0..<0x20:
                index -= 1
                throw error("A line break or tab inside text must be written as \\n or \\t.")
            default: units.append(byte)
            }
        }
        throw error("The closing quote is missing.")
    }

    private mutating func parseEscape() throws -> Unicode.Scalar {
        guard let byte = current else { throw error("The closing quote is missing.") }
        index += 1
        switch byte {
        case UInt8(ascii: "\""): return "\""
        case UInt8(ascii: "\\"): return "\\"
        case UInt8(ascii: "/"): return "/"
        case UInt8(ascii: "b"): return "\u{8}"
        case UInt8(ascii: "f"): return "\u{c}"
        case UInt8(ascii: "n"): return "\n"
        case UInt8(ascii: "r"): return "\r"
        case UInt8(ascii: "t"): return "\t"
        case UInt8(ascii: "u"):
            let first = try parseHex()
            if let scalar = Unicode.Scalar(first) { return scalar }
            // Characters such as emoji are written as two halves.
            let start = index
            if (0xD800..<0xDC00).contains(first), take("\\"), take("u") {
                let second = try parseHex()
                if (0xDC00..<0xE000).contains(second),
                   let scalar = Unicode.Scalar(0x10000 + (first - 0xD800) << 10 + (second - 0xDC00)) { return scalar }
            }
            index = start
            return "\u{FFFD}"
        default:
            index -= 1
            throw error("This character cannot follow a backslash.")
        }
    }

    private mutating func parseHex() throws -> UInt32 {
        guard index + 4 <= bytes.count, bytes[index..<index + 4].allSatisfy({ isxdigit(Int32($0)) != 0 }),
              let value = UInt32(String(decoding: bytes[index..<index + 4], as: UTF8.self), radix: 16) else {
            throw error("\\u needs four hexadecimal digits.")
        }
        index += 4
        return value
    }

    private mutating func parseNumber() throws -> String {
        let start = index
        _ = take("-")
        if take("0") {
            if let byte = current, isDigit(byte) { throw error("A number cannot start with 0.") }
        } else {
            try takeDigits()
        }
        if take(".") { try takeDigits() }
        if take("e") || take("E") {
            if !take("+") { _ = take("-") }
            try takeDigits()
        }
        return String(decoding: bytes[start..<index], as: UTF8.self)
    }

    private mutating func takeDigits() throws {
        guard let byte = current, isDigit(byte) else { throw error("A digit is expected here.") }
        while let byte = current, isDigit(byte) { index += 1 }
    }

    // MARK: - Reading

    private var current: UInt8? { index < bytes.count ? bytes[index] : nil }

    private func isDigit(_ byte: UInt8) -> Bool { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) }

    private mutating func skipSpace() {
        while let byte = current, [0x20, 0x09, 0x0A, 0x0D].contains(byte) { index += 1 }
    }

    private mutating func take(_ character: Unicode.Scalar) -> Bool {
        guard current == UInt8(ascii: character) else { return false }
        index += 1
        return true
    }

    private mutating func take(word: String) -> Bool {
        guard bytes[index...].starts(with: word.utf8) else { return false }
        index += word.utf8.count
        return true
    }

    private func error(_ message: String) -> JSONParseError {
        let before = bytes.prefix(index)
        let lineStart = before.lastIndex(of: 0x0A).map { $0 + 1 } ?? 0
        return JSONParseError(
            message: message, line: before.count { $0 == 0x0A } + 1,
            column: String(decoding: before[lineStart...], as: UTF8.self).count + 1
        )
    }
}
