// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

struct ProjectArtifactFinder {
    let roots: [String]
    var maxDepth = 8

    func find(_ artifacts: [ProjectArtifact]) throws -> [String] {
        var results: Set<String> = []
        for root in roots {
            try search(root, depth: 0, artifacts: artifacts, results: &results)
        }
        return results.sorted()
    }

    /// Folders to never enter. All artifact names are listed, so one rule does not search
    /// inside another rule's folders (a package in node_modules has its own package.json).
    private static let skipped: Set<String> = ["node_modules", "Pods", "build", "venv", "vendor", "Library"]

    private func search(
        _ directory: String, depth: Int, artifacts: [ProjectArtifact], results: inout Set<String>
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
            if artifacts.contains(where: { $0.folderName == name && names.contains($0.markerFile) }) {
                results.insert(directory + "/" + name)
            } else if !name.hasPrefix("."), !Self.skipped.contains(name) {
                try search(directory + "/" + name, depth: depth + 1, artifacts: artifacts, results: &results)
            }
        }
    }
}
