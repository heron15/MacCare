// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// One text to look for in file names, and what happens to it.
public struct RenameRule: Codable, Sendable, Equatable, Identifiable {
    public enum Action: String, Codable, Sendable, CaseIterable, Identifiable {
        case remove, space, text

        public var id: Self { self }
    }

    public let id: UUID
    public var find: String
    public var action: Action
    /// Only used by `Action.text`.
    public var replacement: String

    public init(id: UUID = UUID(), find: String = "", action: Action = .remove, replacement: String = "") {
        self.id = id
        self.find = find
        self.action = action
        self.replacement = replacement
    }

    var insertedText: String {
        switch action {
        case .remove: ""
        case .space: " "
        case .text: replacement
        }
    }

    /// Why this rule cannot be used. macOS separates folders with these signs.
    public var problem: String? { Self.problem(inName: insertedText) }

    static func problem(inName text: String) -> String? {
        text.contains { "/:".contains($0) } ? "A file name cannot contain / or :" : nil
    }
}

public struct RenameOptions: Codable, Sendable, Equatable {
    /// Keeps “org” from being cut out of “George”.
    public var wholeWords = true
    public var matchesCase = false
    /// Removes double spaces, empty brackets and loose signs at the ends of the names that a rule changed.
    public var tidiesUp = true
    public var includesSubfolders = false

    public init() {}
}

/// The rules, ready to be used on many names. They run from top to bottom, each on the result of the one before.
struct RenameFormatter {
    private let steps: [(rule: RenameRule.ID, pattern: NSRegularExpression, template: String)]
    private let tidiesUp: Bool

    init(rules: [RenameRule], options: RenameOptions) {
        tidiesUp = options.tidiesUp
        steps = rules.filter { !$0.find.isEmpty && $0.problem == nil }.compactMap { rule in
            let find = rule.find.precomposedStringWithCanonicalMapping
            var pattern = NSRegularExpression.escapedPattern(for: find)
            if options.wholeWords {
                // A sign such as a dot has no word around it, so only letters and digits need a border.
                // Unlike `\b`, an underscore counts as a border, because downloads use it as a space.
                if find.first?.isWordPart == true { pattern = #"(?<![\p{L}\p{M}\p{N}])"# + pattern }
                if find.last?.isWordPart == true { pattern += #"(?![\p{L}\p{M}\p{N}])"# }
            }
            guard let expression = try? NSRegularExpression(pattern: pattern, options: options.matchesCase ? [] : .caseInsensitive) else { return nil }
            return (rule.id, expression, NSRegularExpression.escapedTemplate(for: rule.insertedText))
        }
    }

    /// The new name, and the rules that found something in it. Takes a name without its extension.
    func format(_ name: String) -> (name: String, matched: [RenameRule.ID]) {
        // Files can store é or য় in two parts, while the keyboard types one.
        var result = name.precomposedStringWithCanonicalMapping
        var matched: [RenameRule.ID] = []
        for step in steps {
            let new = NSMutableString(string: result)
            guard step.pattern.replaceMatches(in: new, range: NSRange(location: 0, length: new.length), withTemplate: step.template) > 0 else { continue }
            matched.append(step.rule)
            result = new as String
        }
        guard !matched.isEmpty, result != name else { return (name, matched) }
        return (tidiesUp ? Self.tidied(result) : result, matched)
    }

    private static func tidied(_ name: String) -> String {
        let text = name
            .replacingOccurrences(of: #"\(\s*\)|\[\s*\]|\{\s*\}"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " -_"))
        // A dot at the start would hide the file.
        return String(text.drop { " -_.".contains($0) })
    }
}

private extension Character {
    var isWordPart: Bool { isLetter || isNumber }
}
