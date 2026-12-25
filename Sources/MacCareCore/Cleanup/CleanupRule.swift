// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public enum CleanupCategory: String, Sendable, CaseIterable, Identifiable {
    case developer, projects, applications, system

    public var id: Self { self }
}

public enum CleanupSafety: Sendable {
    /// Rebuilt or downloaded again automatically.
    case safe
    /// Usually fine, but the user should look first.
    case review
}

public enum RemovalMethod: Sendable {
    /// Frees space immediately. Only for data that tools recreate, and for emptying the Trash.
    case permanent
    /// Recoverable. Space is freed once the Trash is emptied.
    case trash
}

/// Describes one kind of removable data. Rules are the only source of deletable locations:
/// `DeletionGuard` refuses anything a rule does not cover.
public struct CleanupRule: Sendable, Identifiable {
    enum Source: Sendable {
        /// Exact folders, relative to the home folder.
        case folders([String])
        /// Every item directly inside a folder, relative to the home folder.
        case contents(of: String, excluding: Exclusions = Exclusions())
        /// Generated folders inside the user's projects.
        case projectArtifacts([ProjectArtifact])
        /// Files with these extensions at any depth inside folders, relative to the home folder. They have their own scan.
        case files(in: [String], extensions: Set<String>)
    }

    struct Exclusions: Sendable {
        var names: Set<String> = []
        var prefixes: [String] = []

        func contains(_ name: String) -> Bool {
            names.contains(name) || prefixes.contains(where: name.hasPrefix)
        }
    }

    public let id: String
    public let name: String
    public let detail: String
    public let guide: CleanupGuide
    public let category: CleanupCategory
    public let safety: CleanupSafety
    public let removal: RemovalMethod
    let source: Source
    /// Bundle ID prefixes of apps that must be closed first.
    var blockingApps: [String] = []
    /// Developer tools that must be stopped first.
    var blockingTools: Set<DeveloperTool> = []
    /// Go stores modules read-only, which blocks deletion until permissions are changed.
    var hasReadOnlyFolders = false
}

public struct CleanupItem: Sendable, Identifiable, Equatable {
    public let ruleID: CleanupRule.ID
    public let path: String
    public let title: String
    public let size: Int64
    public let lastModified: Date?
    /// Why the item cannot be removed right now, for example because its app is open.
    public let blockedReason: String?

    public var id: String { path }
    public var url: URL { URL(fileURLWithPath: path) }
}

/// A generated folder and the project it belongs to.
public struct ProjectBuild: Sendable, Identifiable, Equatable {
    public let projectPath: String
    public let item: CleanupItem
    /// The project runs again only after its packages are installed.
    public let needsInstall: Bool

    public var id: CleanupItem.ID { item.id }
    /// Path inside the project, such as `ios/Pods`.
    public var name: String { String(item.path.dropFirst(projectPath.count + 1)) }
}
