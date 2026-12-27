// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Splits Dart code into words, texts and signs. Knows just enough of the language to tell code from comments and
/// texts, which a plain text search cannot. Positions are bytes, so a file can be changed without touching the rest.
struct DartLexer {
    enum Part: Equatable, Sendable {
        case text(String)
        /// A plain name in a text, such as `$_basePath` or `${AssetsPath.icons}`.
        case name(String)
        /// Anything else in `${…}`. Its value is only known when the app runs.
        case unknown
    }

    enum Kind: Equatable {
        case word(String)
        case string([Part])
        case number(String)
        case sign(UInt8)
    }

    struct Token {
        let kind: Kind
        let range: Range<Int>

        func isSign(_ character: Character) -> Bool { kind == .sign(character.asciiValue!) }
        var word: String? { if case let .word(word) = kind { word } else { nil } }
    }

    private let bytes: [UInt8]
    private var position: Int
    private let end: Int

    static func tokens(of bytes: [UInt8]) -> [Token] {
        var lexer = DartLexer(bytes: bytes, position: 0, end: bytes.count)
        return lexer.read(untilBrace: false)
    }

    private init(bytes: [UInt8], position: Int, end: Int) {
        (self.bytes, self.position, self.end) = (bytes, position, end)
    }

    private func byte(_ offset: Int = 0) -> UInt8 { position + offset < end ? bytes[position + offset] : 0 }

    private static func isWordStart(_ byte: UInt8) -> Bool { (65...90).contains(byte) || (97...122).contains(byte) || byte == 95 || byte == 36 || byte >= 128 }
    private static func isDigit(_ byte: UInt8) -> Bool { (48...57).contains(byte) }

    /// With `untilBrace`, stops behind the brace that closes an expression inside a text.
    private mutating func read(untilBrace: Bool) -> [Token] {
        var tokens: [Token] = []
        var depth = 0
        while position < end {
            let start = position
            let current = byte()
            if current == 47, byte(1) == 47 {
                while position < end, byte() != 10 { position += 1 }
            } else if current == 47, byte(1) == 42 {
                skipBlockComment()
            } else if current == 34 || current == 39 {
                let parts = readString(isRaw: false, into: &tokens)
                tokens.append(Token(kind: .string(parts), range: start..<position))
            } else if current == 114, byte(1) == 34 || byte(1) == 39 {
                position += 1
                let parts = readString(isRaw: true, into: &tokens)
                tokens.append(Token(kind: .string(parts), range: start..<position))
            } else if Self.isWordStart(current) {
                while position < end, Self.isWordStart(byte()) || Self.isDigit(byte()) { position += 1 }
                tokens.append(Token(kind: .word(text(start..<position)), range: start..<position))
            } else if Self.isDigit(current) {
                while position < end, Self.isWordStart(byte()) || Self.isDigit(byte()) { position += 1 }
                tokens.append(Token(kind: .number(text(start..<position)), range: start..<position))
            } else {
                position += 1
                if current <= 32 { continue }
                if untilBrace {
                    if current == 123 { depth += 1 }
                    if current == 125 {
                        if depth == 0 { return tokens }
                        depth -= 1
                    }
                }
                tokens.append(Token(kind: .sign(current), range: start..<position))
            }
        }
        return tokens
    }

    /// Dart allows a comment inside a comment.
    private mutating func skipBlockComment() {
        var depth = 0
        repeat {
            if byte() == 47, byte(1) == 42 { (depth, position) = (depth + 1, position + 2) }
            else if byte() == 42, byte(1) == 47 { (depth, position) = (depth - 1, position + 2) }
            else { position += 1 }
        } while depth > 0 && position < end
    }

    /// What is written inside `${…}` is code, so its words go to `tokens`. A plain name is only noted as a part.
    private mutating func readString(isRaw: Bool, into tokens: inout [Token]) -> [Part] {
        let quote = byte()
        let isLong = byte(1) == quote && byte(2) == quote
        position += isLong ? 3 : 1
        var parts: [Part] = []
        var plain: [UInt8] = []
        func flush() { if !plain.isEmpty { parts.append(.text(String(decoding: plain, as: UTF8.self))); plain = [] } }

        while position < end {
            let current = byte()
            if current == quote, !isLong || (byte(1) == quote && byte(2) == quote) {
                position += isLong ? 3 : 1
                break
            }
            // A line end cannot be part of a short text, so the code is not finished yet. Going on would swallow the rest.
            if current == 10, !isLong { break }
            if current == 92, !isRaw {
                plain.append(byte(1))
                position += 2
            } else if current == 36, !isRaw, byte(1) == 123 {
                flush()
                position += 2
                let inner = read(untilBrace: true)
                if let name = Self.name(of: inner) {
                    parts.append(.name(name))
                } else {
                    tokens += inner
                    parts.append(.unknown)
                }
            } else if current == 36, !isRaw, Self.isWordStart(byte(1)), byte(1) != 36 {
                flush()
                position += 1
                let start = position
                while position < end, byte() != 36, Self.isWordStart(byte()) || Self.isDigit(byte()) { position += 1 }
                parts.append(.name(text(start..<position)))
            } else {
                plain.append(current)
                position += 1
            }
        }
        position = min(position, end)
        flush()
        return parts
    }

    private static func name(of tokens: [Token]) -> String? {
        switch tokens.count {
        case 1: tokens[0].word
        case 3 where tokens[1].isSign("."): tokens[0].word.flatMap { first in tokens[2].word.map { "\(first).\($0)" } }
        default: nil
        }
    }

    private func text(_ range: Range<Int>) -> String { String(decoding: bytes[range], as: UTF8.self) }
}

/// A constant in a class, such as `static const String logo = 'assets/images/logo.png';`.
struct DartConstant: Equatable, Sendable {
    enum Value: Equatable, Sendable {
        case string([DartLexer.Part])
        /// `0xAARRGGBB`. Nil for a color that is written in another way, such as `Colors.transparent`.
        case color(UInt32?)
    }

    let className: String
    let name: String
    let value: Value
    /// The whole statement with its semicolon.
    let range: Range<Int>
    /// Behind the brace that opens the class, up to the one that closes it.
    var classBody: Range<Int>

    var fullName: String { "\(className).\(name)" }
}

/// What matters in one Dart file. Small, because a large app has thousands of them.
struct DartFacts: Sendable {
    /// Hashes of names with a dot, such as `AssetsPath.logo`. A rare clash only makes something count as used.
    private(set) var members: Set<Int> = []
    private(set) var constants: [DartConstant] = []
    /// Names of the file's own constants that are used in the same file without the class name.
    private(set) var ownUses: Set<String> = []
    /// Texts that could name a file. The values of `constants` are not among them.
    private(set) var strings: [[DartLexer.Part]] = []
    /// Packages it imports or exports.
    private(set) var packages: Set<String> = []

    static func key(_ fullName: String) -> Int { fullName.hashValue }

    init(_ bytes: [UInt8]) {
        let tokens = DartLexer.tokens(of: bytes)
        constants = Self.constants(in: tokens)
        let names = Set(constants.map(\.name))
        let declarations = constants.map(\.range)
        var declaration = 0

        for (index, token) in tokens.enumerated() {
            while declaration < declarations.count, declarations[declaration].upperBound <= token.range.lowerBound { declaration += 1 }
            let isDeclaration = declaration < declarations.count && declarations[declaration].contains(token.range.lowerBound)
            switch token.kind {
            case let .word(word):
                let followsDot = index > 0 && tokens[index - 1].isSign(".")
                if followsDot {
                    if index > 1, let owner = tokens[index - 2].word { members.insert(Self.key("\(owner).\(word)")) }
                } else if names.contains(word), !isDeclaration || constants[declaration].name != word {
                    ownUses.insert(word)
                }
            case let .string(parts):
                if index > 0, ["import", "export"].contains(tokens[index - 1].word) {
                    if case let .text(address)? = parts.first, address.hasPrefix("package:"), let slash = address.firstIndex(of: "/") {
                        packages.insert(String(address[address.index(address.startIndex, offsetBy: 8)..<slash]))
                    }
                } else if !isDeclaration, Self.couldNameFile(parts) {
                    strings.append(parts)
                } else if !isDeclaration {
                    for case let .name(name) in parts {
                        if name.contains(".") { members.insert(Self.key(name)) } else if names.contains(name) { ownUses.insert(name) }
                    }
                }
            case .number, .sign:
                break
            }
        }
    }

    private static func couldNameFile(_ parts: [DartLexer.Part]) -> Bool {
        parts.contains { if case let .text(text) = $0 { text.count < 500 && (text.contains("/") || text.contains(".")) && !text.contains("\n") } else { false } }
    }

    /// Finds `static const` and `static final` in classes.
    private static func constants(in tokens: [DartLexer.Token]) -> [DartConstant] {
        var result: [DartConstant] = []
        var depth = 0
        /// The class around the current place, with the depth of its content.
        var open: (name: String, depth: Int, start: Int, first: Int)?
        var pending: String?
        var index = 0
        while index < tokens.count {
            let token = tokens[index]
            if token.isSign("{") {
                depth += 1
                if let name = pending, open == nil { open = (name, depth, token.range.upperBound, result.count) }
                pending = nil
            } else if token.isSign("}") {
                if let current = open, current.depth == depth {
                    for entry in current.first..<result.count { result[entry].classBody = current.start..<token.range.lowerBound }
                    open = nil
                }
                depth -= 1
            } else if token.isSign(";") {
                pending = nil
            } else if let word = token.word {
                if word == "class" || word == "mixin" || word == "extension" || word == "enum", open == nil, index + 1 < tokens.count, let name = tokens[index + 1].word {
                    pending = name == "class" ? pending : name
                } else if word == "static", let current = open, depth == current.depth, let (constant, next) = constant(in: tokens, at: index, className: current.name) {
                    result.append(constant)
                    index = next
                    continue
                }
            }
            index += 1
        }
        return result
    }

    private static func constant(in tokens: [DartLexer.Token], at start: Int, className: String) -> (DartConstant, next: Int)? {
        guard start + 1 < tokens.count, ["const", "final"].contains(tokens[start + 1].word) else { return nil }
        // Only `static const name =` and `static const Type name =`. A list or a map is not a single file or color.
        guard let equals = (start + 3...start + 4).first(where: { $0 < tokens.count && tokens[$0].isSign("=") }),
              let name = tokens[equals - 1].word,
              let end = tokens[equals...].firstIndex(where: { $0.isSign(";") }) else { return nil }
        let type = equals == start + 4 ? tokens[start + 2].word : nil
        let content = tokens[(equals + 1)..<end]
        guard let first = content.first else { return nil }

        let value: DartConstant.Value
        // Texts next to each other are one text.
        let texts = content.compactMap { token -> [DartLexer.Part]? in if case let .string(parts) = token.kind { parts } else { nil } }
        if type == nil || type == "String", texts.count == content.count {
            value = .string(texts.flatMap { $0 })
        } else if type == "Color" || (type == nil && first.word == "Color") {
            value = .color(color(Array(content)))
        } else {
            return nil
        }
        return (DartConstant(className: className, name: name, value: value, range: tokens[start].range.lowerBound..<tokens[end].range.upperBound, classBody: 0..<0), end + 1)
    }

    /// Reads `Color(0xFF1447E6)`.
    private static func color(_ tokens: [DartLexer.Token]) -> UInt32? {
        guard tokens.count == 4, tokens[0].word == "Color", tokens[1].isSign("("), tokens[3].isSign(")"),
              case let .number(text) = tokens[2].kind, text.lowercased().hasPrefix("0x") else { return nil }
        return UInt32(text.dropFirst(2).filter { $0 != "_" }, radix: 16)
    }
}

/// Names as Flutter projects write them.
public enum DartName {
    /// `Home Icon-2.PNG` becomes `home_icon_2`.
    public static func snakeCase(_ text: String) -> String {
        var result = ""
        var previous: Character = "_"
        for character in text {
            if character.isASCII, character.isLetter || character.isNumber {
                if character.isUppercase, previous.isLowercase || previous.isNumber { result.append("_") }
                result.append(character.lowercased())
            } else if !result.isEmpty, result.last != "_" {
                result.append("_")
            }
            previous = character
        }
        while result.last == "_" { result.removeLast() }
        return result
    }

    /// `home_icon` becomes `homeIcon`.
    public static func camelCase(_ text: String) -> String {
        let words = snakeCase(text).split(separator: "_")
        guard let first = words.first else { return "asset" }
        let name = first + words.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
        return name.first!.isNumber || reserved.contains(String(name)) ? "k" + name.prefix(1).uppercased() + name.dropFirst() : String(name)
    }

    static func isValid(_ name: String) -> Bool { name.wholeMatch(of: /[a-z][A-Za-z0-9]*/) != nil && !reserved.contains(name) }

    /// Words of the language that cannot name a constant.
    private static let reserved: Set<String> = [
        "assert", "await", "break", "case", "catch", "class", "const", "continue", "default", "do", "else", "enum", "extends", "false", "final", "finally", "for",
        "if", "in", "is", "new", "null", "rethrow", "return", "super", "switch", "this", "throw", "true", "try", "var", "void", "while", "with", "yield",
    ]
}
