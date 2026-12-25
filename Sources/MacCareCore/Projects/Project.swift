// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// A folder with source code, found in the user's project folders.
public struct Project: Sendable, Equatable, Identifiable {
    public let path: String
    public let isRepository: Bool
    /// The project itself and the packages directly inside it, such as `backend` and `app`.
    public let packages: [ProjectPackage]

    public var id: String { path }
    public var name: String { path.lastPathComponent }
    public var kinds: [ProjectKind] { Array(Set(packages.map(\.kind))).sorted() }
}

public enum ProjectKind: Int, Sendable, CaseIterable, Comparable {
    case flutter, nextJS, react, node, python, go, rust, php, ruby, java, swift

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    /// Kinds that leave large folders inside the project. Go and Ruby keep theirs in one shared place.
    public static let withBuildFolders: [ProjectKind] = [.flutter, .nextJS, .react, .node, .python, .java, .php, .rust, .swift]

    public var title: String {
        switch self {
        case .flutter: "Flutter"
        case .nextJS: "Next.js"
        case .react: "React"
        case .node: "Node.js"
        case .python: "Python"
        case .go: "Go"
        case .rust: "Rust"
        case .php: "PHP"
        case .ruby: "Ruby"
        case .java: "Java / Kotlin"
        case .swift: "Swift"
        }
    }
}

public struct ProjectPackage: Sendable, Equatable, Identifiable {
    public let path: String
    public let kind: ProjectKind
    public let commands: [ProjectCommand]

    public var id: String { "\(path)#\(kind.rawValue)" }
    public var name: String { path.lastPathComponent }
}

public struct ProjectCommand: Sendable, Equatable, Identifiable {
    /// Shell command, run in the package's folder.
    public let line: String
    public var id: String { line }
}

public struct GitStatus: Sendable, Equatable {
    public internal(set) var branch = ""
    /// Files that are changed, new or in conflict.
    public internal(set) var changedFiles = 0
    /// Commits that are not pushed yet.
    public internal(set) var ahead = 0
    /// Commits to pull, as of the last fetch.
    public internal(set) var behind = 0
    public internal(set) var hasUpstream = false

    /// Reads `git status --porcelain=v2 --branch`.
    init(parsing output: String) {
        for line in output.split(separator: "\n") {
            if line.hasPrefix("# branch.head ") {
                branch = String(line.dropFirst(14))
            } else if line.hasPrefix("# branch.upstream ") {
                hasUpstream = true
            } else if line.hasPrefix("# branch.ab ") {
                let counts = line.dropFirst(12).split(separator: " ").compactMap { Int($0) }
                guard counts.count == 2 else { continue }
                (ahead, behind) = (abs(counts[0]), abs(counts[1]))
            } else if !line.hasPrefix("#") {
                changedFiles += 1
            }
        }
    }
}
