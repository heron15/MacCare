// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Decides how well a name fits what was typed.
public enum SearchRanking {
    /// Higher is better, nil means no match. Every typed word must be found, in any order.
    public static func score(_ query: String, name: String, keywords: String = "") -> Int? {
        let words = normalized(query).split(separator: " ")
        guard !words.isEmpty else { return 0 }
        let name = normalized(name)
        let keywords = normalized(keywords)
        var total = 0
        for word in words {
            guard let score = score(word, name: name) ?? (contains(word, in: keywords) ? 20 : nil) else { return nil }
            total += score
        }
        // With the same match, the shorter name is the closer one.
        return total * 100 - min(name.count, 99)
    }

    private static func score(_ word: Substring, name: String) -> Int? {
        if name == word { return 100 }
        if name.hasPrefix(word) { return 80 }
        if contains(word, in: name) { return 60 }
        if name.contains(word) { return 40 }
        let initials = String(name.split(separator: " ").compactMap(\.first))
        return word.count > 1 && initials.hasPrefix(word) ? 50 : nil
    }

    /// At the start of a word.
    private static func contains(_ word: Substring, in text: String) -> Bool {
        text.split { !$0.isLetter && !$0.isNumber }.contains { $0.hasPrefix(word) }
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
