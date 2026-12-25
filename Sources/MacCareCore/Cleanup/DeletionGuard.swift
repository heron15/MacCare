// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Darwin
import Foundation

public enum DeletionError: LocalizedError, Equatable {
    case notCovered
    case symbolicLink
    case missing
    case inUse(String)

    public var errorDescription: String? {
        switch self {
        case .notCovered: "Skipped, because this location is not on the list of cleanable folders."
        case .symbolicLink: "Skipped, because the path is a link to another place."
        case .missing: "It no longer exists."
        case let .inUse(reason): "\(reason)."
        }
    }
}

/// The last check before anything is removed. It re-derives permission from the rule instead of
/// trusting the scan result, so a stale or wrong item can never lead to an unrelated deletion.
struct DeletionGuard: Sendable {
    let homeDirectory: String
    let projectRoots: [String]

    func validate(_ path: String, rule: CleanupRule) throws {
        guard Self.isPlainAbsolutePath(path),
              path != homeDirectory, path.isPath(inside: homeDirectory),
              isCovered(path, by: rule) else { throw DeletionError.notCovered }

        var info = stat()
        guard lstat(path, &info) == 0 else { throw DeletionError.missing }

        // A link among a folder's contents is fine, as only the link itself is removed.
        // A linked cache folder means the user moved it somewhere on purpose.
        if case .contents = rule.source {} else if info.st_mode & S_IFMT == S_IFLNK {
            throw DeletionError.symbolicLink
        }
        if case .files = rule.source, info.st_mode & S_IFMT != S_IFREG { throw DeletionError.notCovered }
        // Any link higher up would make the path point somewhere else than it says.
        let parent = path.deletingLastPathComponent
        guard Self.realPath(parent) == parent else { throw DeletionError.symbolicLink }
    }

    private func isCovered(_ path: String, by rule: CleanupRule) -> Bool {
        let parent = path.deletingLastPathComponent
        let name = path.lastPathComponent
        switch rule.source {
        case let .folders(folders):
            return folders.contains { homeDirectory + "/" + $0 == path }
        case let .contents(folder, exclusions):
            return parent == homeDirectory + "/" + folder && !exclusions.contains(name)
        case let .projectArtifacts(artifacts):
            return projectRoots.contains { parent.isPath(inside: $0) } && artifacts.contains { $0.covers(path) }
        case let .files(folders, extensions):
            return !name.hasPrefix(".") && extensions.contains((name as NSString).pathExtension.lowercased())
                && folders.contains { parent.isPath(inside: homeDirectory + "/" + $0) }
        }
    }

    /// No `.`, `..` or empty parts that could make the path mean something else.
    private static func isPlainAbsolutePath(_ path: String) -> Bool {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        return parts.count > 1 && parts[0].isEmpty && parts.dropFirst().allSatisfy { !["", ".", ".."].contains($0) }
    }

    static func realPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}
