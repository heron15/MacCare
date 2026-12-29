// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Gives every file the same name and a number, such as `Book 1.jpg` and `Book 2.mp4`.
public struct RenameNumbering: Codable, Sendable, Equatable {
    public enum Style: String, Codable, Sendable, CaseIterable, Identifiable {
        case space, dash, underscore, brackets, attached, before, beforeWithDot

        public var id: Self { self }
    }

    public static let startRange = 0...999_999
    public static let digitRange = 1...4

    /// The name all files get. Nothing is renamed while it is empty.
    public var name = ""
    public var style: Style = .space
    public var start = 1
    /// Shorter numbers get zeros in front: 3 makes `001`.
    public var digits = 1
    public var includesFolders = false

    public init() {}

    public var problem: String? { RenameRule.problem(inName: name) }

    /// The name without extension for a number.
    public func baseName(_ number: Int) -> String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = String(number)
        let number = String(repeating: "0", count: max(0, self.digits - digits.count)) + digits
        return switch style {
        case .space: "\(name) \(number)"
        case .dash: "\(name)-\(number)"
        case .underscore: "\(name)_\(number)"
        case .brackets: "\(name) (\(number))"
        case .attached: "\(name)\(number)"
        case .before: "\(number) \(name)"
        case .beforeWithDot: "\(number). \(name)"
        }
    }

    var isUsable: Bool { problem == nil && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// The order of the list, which is also the order of the numbers.
public enum RenameOrder: String, Codable, Sendable, CaseIterable, Identifiable {
    case name, oldestFirst, newestFirst
    /// Moved by hand. A list that is read again starts by name.
    case custom

    public var id: Self { self }

    public func sorted(_ items: [RenameItem]) -> [RenameItem] {
        items.sorted { first, second in
            if first.created != second.created {
                switch self {
                case .oldestFirst: return first.created < second.created
                case .newestFirst: return first.created > second.created
                case .name, .custom: break
                }
            }
            return first.path.localizedStandardCompare(second.path) == .orderedAscending
        }
    }
}
