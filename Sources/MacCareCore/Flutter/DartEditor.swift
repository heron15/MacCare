// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Adds, renames and removes constants in Dart code. Works on bytes, so everything else in the file stays exactly as it is.
struct DartEditor {
    private(set) var bytes: [UInt8]

    init(_ bytes: [UInt8]) { self.bytes = bytes }

    var constants: [DartConstant] { DartFacts(bytes).constants }
    private var lineEnd: String { bytes.contains(13) ? "\r\n" : "\n" }

    // MARK: Removing

    /// Removes the constant together with its line and the `///` comment above it.
    mutating func remove(_ fullName: String) {
        guard let constant = constants.first(where: { $0.fullName == fullName }) else { return }
        var (start, end) = (constant.range.lowerBound, constant.range.upperBound)
        let lineStart = startOfLine(start)
        guard isBlank(lineStart..<start) else {
            bytes.removeSubrange(start..<end)
            return
        }
        var rest = end
        while rest < bytes.count, bytes[rest] == 32 || bytes[rest] == 9 || bytes[rest] == 13 { rest += 1 }
        let hasComment = rest + 1 < bytes.count && bytes[rest] == 47 && bytes[rest + 1] == 47
        if rest == bytes.count || bytes[rest] == 10 || hasComment {
            // A comment behind it on the same line was about this constant.
            while rest < bytes.count, bytes[rest] != 10 { rest += 1 }
            start = lineStart
            end = min(rest + 1, bytes.count)
            while start > 0 {
                let above = startOfLine(start - 1)
                guard String(decoding: bytes[above..<start], as: UTF8.self).firstMatch(of: /^\s*\/\/\//) != nil else { break }
                start = above
            }
        }
        bytes.removeSubrange(start..<end)
    }

    // MARK: Adding

    /// Adds `static const String name = "$_iconBasePath/home.svg";` below the constants of the same folder, in the style
    /// the class already has. Returns the name, which gets a number when it is taken. Nil when there is no such class.
    mutating func addAsset(_ path: String, name: String, to className: String) -> String? {
        let own = constants.filter { $0.className == className }
        let values = Self.values(of: own)
        guard let name = freeName(name, in: own) else { return nil }
        // The longest known start, such as `$_iconBasePath`, keeps the code the way its author wrote it.
        let start = own.filter { constant in values[constant.name].map { path.hasPrefix($0 + "/") } == true }.max { values[$0.name]!.count < values[$1.name]!.count }
        let text = start.map { "$\($0.name)" + path.dropFirst(values[$0.name]!.count) } ?? path
        let quote = own.last.map { usesDoubleQuotes($0) } == true ? "\"" : "'"
        let folder = path.deletingLastPathComponent
        let neighbor = own.last { values[$0.name]?.deletingLastPathComponent == folder && $0.name != start?.name } ?? own.last
        return insert("static const String \(name) = \(quote)\(text)\(quote);", behind: neighbor, in: className) ? name : nil
    }

    mutating func addColor(_ value: UInt32, name: String, to className: String) -> String? {
        let own = constants.filter { $0.className == className }
        guard let name = freeName(name, in: own) else { return nil }
        let hex = String(value, radix: 16, uppercase: true)
        let color = "Color(0x\(String(repeating: "0", count: 8 - hex.count))\(hex))"
        return insert("static const Color \(name) = \(color);", behind: own.last, in: className) ? name : nil
    }

    private func freeName(_ name: String, in constants: [DartConstant]) -> String? {
        // Also not the name of a method or list in the class.
        let words = Set(DartLexer.tokens(of: bytes).compactMap(\.word))
        guard DartName.isValid(name) else { return nil }
        return ([name] + (2...999).map { "\(name)\($0)" }).first { !words.contains($0) }
    }

    private func usesDoubleQuotes(_ constant: DartConstant) -> Bool { bytes[constant.range].first { $0 == 34 || $0 == 39 } == 34 }

    private mutating func insert(_ statement: String, behind neighbor: DartConstant?, in className: String) -> Bool {
        if let neighbor {
            var end = neighbor.range.upperBound
            while end < bytes.count, bytes[end] != 10 { end += 1 }
            let lineStart = startOfLine(neighbor.range.lowerBound)
            let indent = isBlank(lineStart..<neighbor.range.lowerBound) ? String(decoding: bytes[lineStart..<neighbor.range.lowerBound], as: UTF8.self) : "  "
            guard end < neighbor.classBody.upperBound else {
                // The whole class is on one line.
                bytes.insert(contentsOf: Array(" \(statement)".utf8), at: neighbor.range.upperBound)
                return true
            }
            bytes.insert(contentsOf: Array("\(indent)\(statement)\(lineEnd)".utf8), at: end + 1)
            return true
        }
        let tokens = DartLexer.tokens(of: bytes)
        guard let word = tokens.indices.dropLast().first(where: { tokens[$0].word == "class" && tokens[$0 + 1].word == className }),
              let brace = tokens[word...].first(where: { $0.isSign("{") }) else { return false }
        bytes.insert(contentsOf: Array("\(lineEnd)  \(statement)".utf8), at: brace.range.upperBound)
        return true
    }

    // MARK: Renaming

    /// Changes the value of a constant when it holds the path, and keeps a start such as `$_iconBasePath`.
    mutating func replaceFileName(of old: String, with new: String) {
        let values = Dictionary(grouping: constants, by: \.className).mapValues(Self.values)
        for constant in constants.reversed() where values[constant.className]?[constant.name] == old {
            let (from, to) = (Array(old.lastPathComponent.utf8), Array(new.lastPathComponent.utf8))
            if let place = bytes[constant.range].lastRange(of: from) { bytes.replaceSubrange(place, with: to) }
        }
    }

    /// Changes texts that are exactly the path.
    mutating func replaceText(_ old: String, with new: String) {
        for token in DartLexer.tokens(of: bytes).reversed() where token.kind == .string([.text(old)]) {
            if let place = bytes[token.range].lastRange(of: Array(old.utf8)) { bytes.replaceSubrange(place, with: Array(new.utf8)) }
        }
    }

    /// Changes `AssetsPath.old` to `AssetsPath.new`, and in its own class also the name itself.
    mutating func renameConstant(_ className: String, from old: String, to new: String) {
        let tokens = DartLexer.tokens(of: bytes)
        let own = constants.first { $0.fullName == "\(className).\(old)" }
        let member = "\(className).\(old)"
        var places: [Range<Int>] = []
        for (index, token) in tokens.enumerated() {
            switch token.kind {
            case .word(old):
                let followsDot = index > 0 && tokens[index - 1].isSign(".")
                let isMember = followsDot && index > 1 && tokens[index - 2].word == className
                let isOwn = !followsDot && own.map { $0.classBody.contains(token.range.lowerBound) } == true
                if isMember || isOwn { places.append(token.range) }
            case let .string(parts):
                let name = parts.contains(.name(member)) ? "${\(member)}" : own != nil && parts.contains(.name(old)) ? "${\(old)}" : nil
                guard let name else { continue }
                for place in bytes[token.range].ranges(of: Array(name.utf8)) { places.append(place.upperBound - 1 - old.utf8.count..<place.upperBound - 1) }
                if own != nil {
                    // `$old`, but not `$older`.
                    for place in bytes[token.range].ranges(of: Array("$\(old)".utf8)) where !(bytes[place.upperBound].isWordByte) { places.append(place.lowerBound + 1..<place.upperBound) }
                }
            default: break
            }
        }
        for place in Set(places).sorted(by: { $0.lowerBound > $1.lowerBound }) { bytes.replaceSubrange(place, with: Array(new.utf8)) }
    }

    // MARK: Helpers

    /// Values of the constants of one class, by name.
    private static func values(of constants: [DartConstant]) -> [String: String] {
        var values: [String: String] = [:]
        for _ in 0..<4 {
            for constant in constants where values[constant.name] == nil {
                guard case let .string(parts) = constant.value else { continue }
                var text: String? = ""
                for part in parts {
                    switch part {
                    case let .text(more): text? += more
                    case let .name(name): text = values[name.lastNamePart].flatMap { value in text.map { $0 + value } }
                    case .unknown: text = nil
                    }
                }
                values[constant.name] = text
            }
        }
        return values
    }

    private func startOfLine(_ position: Int) -> Int {
        var position = position
        while position > 0, bytes[position - 1] != 10 { position -= 1 }
        return position
    }

    private func isBlank(_ range: Range<Int>) -> Bool { bytes[range].allSatisfy { $0 == 32 || $0 == 9 } }
}

private extension String {
    var lastNamePart: String { String(split(separator: ".").last ?? "") }
}

private extension ArraySlice<UInt8> {
    func lastRange(of part: [UInt8]) -> Range<Int>? {
        guard !part.isEmpty, count >= part.count else { return nil }
        return stride(from: endIndex - part.count, through: startIndex, by: -1).first { self[$0..<$0 + part.count].elementsEqual(part) }.map { $0..<$0 + part.count }
    }
}

private extension UInt8 {
    var isWordByte: Bool { (65...90).contains(self) || (97...122).contains(self) || (48...57).contains(self) || self == 95 || self >= 128 }
}
