// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Pages a person typed, such as `1-3, 5, 8-`.
public enum PageSelection {
    /// Each part as page indexes, counted from 0. An empty text means all pages in one part.
    public static func parse(_ text: String, pageCount: Int) throws -> [[Int]] {
        // Digits of other scripts, such as ১২৩, count too.
        let text = String(text.map { character in character.wholeNumberValue.map { Character(String($0 % 10)) } ?? character })
        let parts = text.split { $0 == "," || $0 == ";" }.map { $0.filter { !$0.isWhitespace } }.filter { !$0.isEmpty }
        guard !parts.isEmpty else { return [Array(0..<pageCount)] }
        return try parts.map { part in
            guard let match = part.wholeMatch(of: /([0-9]{1,6})(?:[-–]([0-9]{0,6}))?/), let first = Int(match.1) else {
                throw TextToolError("“\(part)” is not a page. Write pages like 1-3, 5.")
            }
            let last = match.2.map { $0.isEmpty ? pageCount : Int($0) ?? 0 } ?? first
            guard first >= 1, last >= first else { throw TextToolError("“\(part)” is not a page. Write pages like 1-3, 5.") }
            guard last <= pageCount else {
                throw TextToolError(pageCount == 1 ? "This PDF has only 1 page." : "This PDF has only \(pageCount) pages.")
            }
            return Array(first - 1...last - 1)
        }
    }
}
