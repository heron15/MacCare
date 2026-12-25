// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// The parts of a `package.json` MacCare needs.
struct PackageManifest {
    let scripts: Set<String>
    let dependencies: Set<String>
    let hasWorkspaces: Bool

    /// Nil when the folder has no readable `package.json`.
    init?(folder: String) {
        guard let data = FileManager.default.contents(atPath: folder + "/package.json"), data.count < 2_000_000,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        func names(_ key: String) -> Set<String> { Set((object[key] as? [String: Any] ?? [:]).keys) }
        scripts = names("scripts")
        dependencies = names("dependencies").union(names("devDependencies"))
        hasWorkspaces = object["workspaces"] != nil
    }

    var kind: ProjectKind {
        if dependencies.contains("next") { return .nextJS }
        return dependencies.contains("react") || dependencies.contains("react-native") ? .react : .node
    }
}
