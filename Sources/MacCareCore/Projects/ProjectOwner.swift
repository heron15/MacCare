// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// The project a generated folder belongs to. `android/.gradle` of a Flutter app belongs to that app,
/// and `apps/web/node_modules` of a monorepo belongs to the monorepo.
struct ProjectOwner: Hashable {
    let path: String
    let ecosystem: ProjectKind

    private static let platformFolders: Set<String> = ["android", "ios", "macos"]
    private static let workspaceFiles = ["pnpm-workspace.yaml", "lerna.json"]
    private static let maximumClimb = 5
    private static let gradleRoots = ["settings.gradle", "settings.gradle.kts"]

    /// `folder` is the one that contains the generated folder.
    init(of folder: String, ecosystem: ProjectKind) {
        let app = ecosystem == .java || ecosystem == .swift ? Self.app(around: folder) : nil
        let ecosystem = app?.ecosystem ?? ecosystem
        let start = app?.path ?? folder
        self.ecosystem = ecosystem
        path = switch ecosystem {
        case .node: Self.topmost(from: start) { Self.has(Self.workspaceFiles, in: $0) || PackageManifest(folder: $0)?.hasWorkspaces == true }
        case .java: Self.topmost(from: start) { Self.has(Self.gradleRoots, in: $0) }
        default: start
        }
    }

    /// JavaScript projects are named after their main framework, also when only a part of a monorepo uses it.
    static func kinds(of owned: [(owner: ProjectOwner, folder: String)]) -> [ProjectOwner: ProjectKind] {
        Dictionary(grouping: owned, by: \.owner).reduce(into: [:]) { kinds, entry in
            let (owner, members) = entry
            guard owner.ecosystem == .node else { return kinds[owner] = owner.ecosystem }
            let folders = Set(members.map(\.folder)).union([owner.path])
            kinds[owner] = folders.compactMap { PackageManifest(folder: $0)?.kind }.min() ?? .node
        }
    }

    /// The Flutter or React Native app that has this folder as its native part, such as `android` or `android/app`.
    private static func app(around folder: String) -> (path: String, ecosystem: ProjectKind)? {
        for native in [folder, folder.deletingLastPathComponent] where platformFolders.contains(native.lastPathComponent) {
            let app = native.deletingLastPathComponent
            if has(["pubspec.yaml"], in: app) { return (app, .flutter) }
            if has(["package.json"], in: app) { return (app, .node) }
        }
        return nil
    }

    /// Looks upwards, but not outside the repository or the home folder.
    private static func topmost(from start: String, where isRoot: (String) -> Bool) -> String {
        var result = start
        var folder = start
        for _ in 0..<maximumClimb where folder != "/" && folder != NSHomeDirectory() {
            if isRoot(folder) { result = folder }
            if has([".git"], in: folder) { break }
            folder = folder.deletingLastPathComponent
        }
        return result
    }

    private static func has(_ names: [String], in folder: String) -> Bool {
        names.contains { FileManager.default.fileExists(atPath: folder + "/" + $0) }
    }
}
