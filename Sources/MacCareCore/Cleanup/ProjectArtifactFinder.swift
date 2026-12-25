// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Finds generated folders inside the user's projects.
struct ProjectArtifactFinder {
    struct Match: Hashable {
        let path: String
        let owner: ProjectOwner
    }

    let roots: [String]
    var maxDepth = 8

    func find(_ artifacts: [ProjectArtifact]) throws -> [Match] {
        var results: Set<Match> = []
        for root in roots {
            try search(root, depth: 0, artifacts: artifacts, results: &results)
        }
        return results.sorted { $0.path < $1.path }
    }

    /// Folders to never enter. All artifact names are listed, so one rule does not search
    /// inside another rule's folders (a package in node_modules has its own package.json).
    private static let skipped: Set<String> = [
        "node_modules", "Pods", "build", "dist", "out", "target", "venv", "vendor", "Library",
    ]

    private func search(
        _ directory: String, depth: Int, artifacts: [ProjectArtifact], results: inout Set<Match>
    ) throws {
        try Task.checkCancellation()
        guard depth <= maxDepth else { return }
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey]
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: URL(fileURLWithPath: directory), includingPropertiesForKeys: Array(keys)
        ) else { return }

        let names = Set(children.map(\.lastPathComponent))
        for child in children {
            guard let values = try? child.resourceValues(forKeys: keys),
                  values.isDirectory == true, values.isSymbolicLink != true, values.isPackage != true else { continue }
            let name = child.lastPathComponent
            let path = directory + "/" + name
            if let artifact = artifacts.first(where: { $0.matches(name, siblings: names) && $0.isProven(at: path) }) {
                results.insert(Match(path: path, owner: ProjectOwner(of: directory, ecosystem: artifact.ecosystem)))
            } else if !name.hasPrefix("."), !Self.skipped.contains(name) {
                try search(path, depth: depth + 1, artifacts: artifacts, results: &results)
            }
        }
    }
}
