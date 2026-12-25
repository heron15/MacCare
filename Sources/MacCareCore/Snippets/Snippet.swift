// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// A piece of text and the short word that stands for it.
public struct Snippet: Codable, Sendable, Hashable, Identifiable {
    public var id: UUID
    /// What the user types, such as `;mail`.
    public var shortcut: String
    public var text: String

    public init(id: UUID = UUID(), shortcut: String, text: String) {
        self.id = id
        self.shortcut = shortcut
        self.text = text
    }

    /// The first line, for lists.
    public var title: String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return line.trimmingCharacters(in: .whitespaces)
    }
}

public enum SnippetRules {
    public static let longestShortcut = 32

    /// Nil when the snippet can be saved next to `others`.
    public static func problem(with snippet: Snippet, among others: [Snippet]) -> String? {
        let shortcut = snippet.shortcut
        if shortcut.count < 2 { return "The shortcut needs at least 2 characters." }
        if shortcut.count > longestShortcut { return "The shortcut can have \(longestShortcut) characters at most." }
        if shortcut.contains(where: { $0.isWhitespace || $0.isNewline }) { return "The shortcut cannot contain spaces." }
        if snippet.text.isEmpty { return "Enter the text the shortcut stands for." }
        for other in others where other.id != snippet.id {
            if other.shortcut == shortcut { return "Another snippet already uses this shortcut." }
            // Text is replaced as soon as a shortcut is complete, so the longer one could never be typed.
            if other.shortcut.hasPrefix(shortcut) || shortcut.hasPrefix(other.shortcut) {
                return "“\(other.shortcut)” starts the same way. One of them would never be reached."
            }
        }
        return nil
    }
}

/// Fills in the parts of a snippet that change, such as today's date.
public enum SnippetText {
    public static let placeholders = ["{date}", "{time}", "{clipboard}"]

    public static func needsClipboard(_ text: String) -> Bool { text.contains("{clipboard}") }

    public static func filled(_ text: String, date: Date = .now, clipboard: String?, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        guard text.contains("{") else { return text }
        var dateStyle = Date.FormatStyle(date: .long, time: .omitted, locale: locale)
        dateStyle.timeZone = timeZone
        var timeStyle = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
        timeStyle.timeZone = timeZone
        // One pass, so text that comes from the clipboard is never read as a placeholder itself.
        let values = ["{date}": date.formatted(dateStyle), "{time}": date.formatted(timeStyle), "{clipboard}": clipboard ?? ""]
        var result = ""
        var rest = Substring(text)
        while let start = rest.firstIndex(of: "{") {
            result += rest[..<start]
            rest = rest[start...]
            if let (name, value) = values.first(where: { rest.hasPrefix($0.key) }) {
                result += value
                rest = rest.dropFirst(name.count)
            } else {
                result.append("{")
                rest = rest.dropFirst()
            }
        }
        return result + rest
    }
}

/// Follows what is typed and tells when a shortcut is complete.
/// Only the last few characters are kept, in memory, and nothing is ever stored.
public struct SnippetMatcher: Sendable {
    private let snippets: [Snippet]
    private let capacity: Int
    private var typed: [Character] = []

    public init(snippets: [Snippet]) {
        self.snippets = snippets.filter { $0.shortcut.count >= 2 }
        capacity = self.snippets.map(\.shortcut.count).max() ?? 0
    }

    public var isEmpty: Bool { snippets.isEmpty }

    /// Returns the snippet whose shortcut was just completed.
    public mutating func type(_ characters: String) -> Snippet? {
        guard capacity > 0 else { return nil }
        for character in characters {
            // A shortcut has no spaces, so nothing before one can be part of it.
            if character.isWhitespace || character.isNewline {
                typed.removeAll(keepingCapacity: true)
                continue
            }
            typed.append(character)
            if typed.count > capacity { typed.removeFirst(typed.count - capacity) }
            if let match = snippets.first(where: { typed.suffix($0.shortcut.count).elementsEqual($0.shortcut) }) {
                typed.removeAll(keepingCapacity: true)
                return match
            }
        }
        return nil
    }

    public mutating func deleteLast() {
        if !typed.isEmpty { typed.removeLast() }
    }

    /// After a click or an arrow key the cursor may be anywhere, so what was typed no longer counts.
    public mutating func reset() {
        typed.removeAll(keepingCapacity: true)
    }
}

/// The file the snippets are kept in. Only the user can read it.
public struct SnippetFile: Sendable {
    let url: URL

    public init(url: URL = URL.applicationSupportDirectory.appending(path: "MacCare/snippets.json")) {
        self.url = url
    }

    public func load() -> [Snippet] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Snippet].self, from: data)) ?? []
    }

    public func save(_ snippets: [Snippet]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(snippets).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
