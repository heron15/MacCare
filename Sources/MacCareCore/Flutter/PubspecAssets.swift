// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// The `assets:` list of a `pubspec.yaml`. Changes only single lines, so comments and order stay as they are.
struct PubspecAssets: Equatable {
    private struct Item: Equatable {
        let line: Int
        let path: String
    }

    /// Split at the line feed only, so files with Windows line ends keep them.
    private var lines: [String]
    private var items: [Item] = []
    /// The line with `flutter:` and the one with `assets:`.
    private var flutterLine: Int?
    private var assetsLine: Int?
    /// The first line behind the `flutter:` part.
    private var flutterEnd = 0

    init(_ text: String) {
        lines = text.utf8.split(separator: 10, omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) }
        read()
    }

    var text: String { lines.joined(separator: "\n") }
    var paths: [String] { items.map(\.path) }

    /// A folder brings the files directly in it, and not those in folders inside.
    func contains(_ asset: String) -> Bool {
        items.contains { $0.path == asset || $0.path == asset.deletingLastPathComponent + "/" }
    }

    /// The file without its list, to see whether something else in it names an asset.
    var textOutsideList: String {
        let own = Set(items.map(\.line))
        return lines.enumerated().filter { !own.contains($0.offset) }.map(\.element).joined(separator: "\n")
    }

    private mutating func read() {
        items = []
        (flutterLine, assetsLine) = (nil, nil)
        guard let start = lines.firstIndex(where: { $0.wholeMatch(of: /flutter:\s*(#.*)?/) != nil }) else { return }
        flutterLine = start
        flutterEnd = lines[(start + 1)...].firstIndex { !Self.isEmpty($0) && Self.indent($0) == 0 } ?? lines.count
        guard let list = lines[(start + 1)..<flutterEnd].firstIndex(where: { $0.wholeMatch(of: /\s+assets:\s*(#.*)?/) != nil }) else { return }
        assetsLine = list
        for index in (list + 1)..<max(flutterEnd, list + 1) where !Self.isEmpty(lines[index]) {
            let isItem = lines[index].firstMatch(of: /^\s*-\s/) != nil
            guard Self.indent(lines[index]) > Self.indent(lines[list]) || (isItem && Self.indent(lines[index]) == Self.indent(lines[list])) else { break }
            // `- path: …` is the longer form, with a list of flavors further inside.
            if let first = items.first, Self.indent(lines[index]) > Self.indent(lines[first.line]) { continue }
            if let match = lines[index].wholeMatch(of: /\s*-\s+(?:path:\s*)?["']?([^"'#]+?)["']?\s*(?:#.*)?/) { items.append(Item(line: index, path: String(match.output.1))) }
        }
    }

    private static func isEmpty(_ line: String) -> Bool { line.firstMatch(of: /^\s*(#|$)/) != nil }
    private static func indent(_ line: String) -> Int { line.prefix { $0 == " " }.count }

    /// Puts a folder or file on the list. False when the list is written in a way this cannot change.
    mutating func add(_ path: String) -> Bool {
        if items.contains(where: { $0.path == path }) { return true }
        func line(_ indent: Int, _ text: String, like neighbor: Int) -> String {
            String(repeating: " ", count: indent) + text + (lines[neighbor].utf8.last == 13 ? "\r" : "")
        }
        if let last = items.last {
            // Behind the lines that belong to the last item, such as its flavors.
            var end = last.line + 1
            while end < flutterEnd, !Self.isEmpty(lines[end]), Self.indent(lines[end]) > Self.indent(lines[last.line]) { end += 1 }
            lines.insert(line(Self.indent(lines[last.line]), "- \(path)", like: last.line), at: end)
        } else if let list = assetsLine {
            lines.insert(line(Self.indent(lines[list]) + 2, "- \(path)", like: list), at: list + 1)
        } else if let start = flutterLine {
            guard !lines[start..<flutterEnd].contains(where: { $0.firstMatch(of: /^\s+assets:/) != nil }) else { return false }
            let indent = lines[(start + 1)..<flutterEnd].first { !Self.isEmpty($0) }.map(Self.indent) ?? 2
            lines.insert(contentsOf: [line(indent, "assets:", like: start), line(indent + 2, "- \(path)", like: start)], at: start + 1)
        } else {
            guard !lines.contains(where: { $0.hasPrefix("flutter:") }) else { return false }
            if lines.last?.isEmpty == true { lines.removeLast() }
            lines += ["", "flutter:", "  assets:", "    - \(path)", ""]
        }
        read()
        return contains(path) || paths.contains(path)
    }

    /// Takes a single file off the list. A folder stays, because it can hold other files.
    mutating func remove(file path: String) {
        guard let item = items.first(where: { $0.path == path }) else { return }
        var end = item.line + 1
        while end < flutterEnd, !Self.isEmpty(lines[end]), Self.indent(lines[end]) > Self.indent(lines[item.line]) { end += 1 }
        lines.removeSubrange(item.line..<end)
        // An `assets:` without anything below it is not valid.
        if items.count == 1, let list = assetsLine { lines.remove(at: list) }
        read()
    }
}

/// Values in YAML and JSON files that could name an asset, such as the picture of a splash screen.
enum AssetMentions {
    static func inYAML(_ text: String) -> Set<String> {
        var result: Set<String> = []
        for line in text.split(whereSeparator: \.isNewline) {
            let code = line.prefix { $0 != "#" }
            for part in code.split(whereSeparator: { " \t\"',[]{}".contains($0) }) where part.contains(".") { result.insert(String(part)) }
        }
        return result
    }

    /// Texts between quotation marks or tags, in any language.
    static func inCode(_ text: String) -> Set<String> {
        let parts = text.utf8.split { $0 == 34 || $0 == 39 || $0 == 60 || $0 == 62 || $0 == 10 }
        return Set(parts.lazy.filter { $0.count < 300 && $0.contains(46) }.map { String(decoding: $0, as: UTF8.self) })
    }

    static func inJSON(_ data: Data) -> Set<String> {
        var result: Set<String> = []
        func read(_ value: Any) {
            switch value {
            case let text as String where text.count < 300 && text.contains("."): result.insert(text)
            case let list as [Any]: list.forEach(read)
            case let object as [String: Any]:
                for (key, value) in object {
                    if key.count < 300, key.contains(".") { result.insert(key) }
                    read(value)
                }
            default: break
            }
        }
        if let value = try? JSONSerialization.jsonObject(with: data) { read(value) }
        return result
    }
}
