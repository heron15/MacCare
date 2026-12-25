// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public struct RegexMatch: Sendable, Equatable, Identifiable {
    public let id: Int
    /// Position in UTF-16 units, as `NSString` counts.
    public let range: NSRange
    public let text: String
    /// What each pair of brackets matched. Nil when it took no part.
    public let groups: [String?]
}

public enum RegexTester {
    public struct Result: Sendable, Equatable {
        public var matches: [RegexMatch] = []
        /// More matches exist, or the search took too long.
        public var isIncomplete = false

        public init() {}
    }

    private static let maximumMatches = 1000

    /// Some patterns take practically forever on some texts, so the search stops at the time limit.
    public static func test(_ pattern: String, in text: String, ignoresCase: Bool, dotMatchesLines: Bool = false, timeLimit: TimeInterval = 2) throws -> Result {
        var options: NSRegularExpression.Options = [.anchorsMatchLines]
        if ignoresCase { options.insert(.caseInsensitive) }
        if dotMatchesLines { options.insert(.dotMatchesLineSeparators) }
        guard let expression = try? NSRegularExpression(pattern: pattern, options: options) else {
            throw TextToolError("The pattern is not valid. Check brackets and backslashes.")
        }

        let source = text as NSString
        let deadline = Date.now.addingTimeInterval(timeLimit)
        var result = Result()
        expression.enumerateMatches(in: text, options: .reportProgress, range: NSRange(location: 0, length: source.length)) { match, _, stop in
            if result.matches.count >= maximumMatches || Date.now > deadline {
                result.isIncomplete = true
                stop.pointee = true
                return
            }
            guard let match else { return }
            let groups = (1..<match.numberOfRanges).map { index -> String? in
                let range = match.range(at: index)
                return range.location == NSNotFound ? nil : source.substring(with: range)
            }
            result.matches.append(RegexMatch(id: result.matches.count, range: match.range, text: source.substring(with: match.range), groups: groups))
        }
        return result
    }
}
