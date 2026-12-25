// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// A generated folder inside a project. A name alone is never enough: a file next to it must show which tool
/// made it, and names people also use for their own code need more proof.
struct ProjectArtifact: Sendable {
    enum Proof: Sendable {
        /// Only this tool uses the name.
        case name
        /// The tool leaves this file inside.
        case file(String)
        /// Git ignores the folder and tracks nothing in it, so it holds no source code.
        case ignoredByGit
    }

    /// Ends with `*` when only the start is fixed.
    let folder: String
    /// One of these files is next to the folder.
    let markers: Set<String>
    /// `.node` stands for every kind of JavaScript project.
    let ecosystem: ProjectKind
    var proof: Proof = .name

    func isNamed(_ name: String) -> Bool {
        folder.hasSuffix("*") ? name.hasPrefix(folder.dropLast()) : name == folder
    }

    func matches(_ name: String, siblings: Set<String>) -> Bool {
        isNamed(name) && !markers.isDisjoint(with: siblings)
    }

    func isProven(at path: String) -> Bool {
        switch proof {
        case .name: true
        case let .file(name): FileManager.default.fileExists(atPath: path + "/" + name)
        case .ignoredByGit: GitClient().ignores(path.lastPathComponent, in: path.deletingLastPathComponent)
        }
    }

    /// Reads the disk again, for the check right before a removal.
    func covers(_ path: String) -> Bool {
        let siblings = (try? FileManager.default.contentsOfDirectory(atPath: path.deletingLastPathComponent)) ?? []
        return matches(path.lastPathComponent, siblings: Set(siblings)) && isProven(at: path)
    }
}

extension ProjectArtifact {
    private static let gradle: Set<String> = ["build.gradle", "build.gradle.kts", "settings.gradle", "settings.gradle.kts"]
    private static let python: Set<String> = ["requirements.txt", "pyproject.toml", "Pipfile", "setup.py"]

    /// Created again by the next build.
    static let builds: [ProjectArtifact] = [
        ProjectArtifact(folder: "build", markers: ["pubspec.yaml"], ecosystem: .flutter),
        ProjectArtifact(folder: ".dart_tool", markers: ["pubspec.yaml"], ecosystem: .flutter),
        ProjectArtifact(folder: ".next", markers: ["package.json"], ecosystem: .node),
        ProjectArtifact(folder: ".next-*", markers: ["package.json"], ecosystem: .node, proof: .ignoredByGit),
        ProjectArtifact(folder: ".gradle", markers: gradle, ecosystem: .java),
        ProjectArtifact(folder: "build", markers: gradle, ecosystem: .java, proof: .ignoredByGit),
        ProjectArtifact(folder: "target", markers: ["pom.xml"], ecosystem: .java, proof: .ignoredByGit),
        ProjectArtifact(folder: "target", markers: ["Cargo.toml"], ecosystem: .rust, proof: .file("CACHEDIR.TAG")),
        ProjectArtifact(folder: ".build", markers: ["Package.swift"], ecosystem: .swift),
        ProjectArtifact(folder: "build", markers: ["Podfile"], ecosystem: .swift, proof: .ignoredByGit),
    ] + ["build", "dist", "out", ".open-next", ".turbo", ".nuxt", ".output", ".svelte-kit"].map {
        ProjectArtifact(folder: $0, markers: ["package.json"], ecosystem: .node, proof: .ignoredByGit)
    }

    /// Need an install command afterwards.
    static let dependencies: [ProjectArtifact] = [
        ProjectArtifact(folder: "node_modules", markers: ["package.json"], ecosystem: .node),
        ProjectArtifact(folder: "Pods", markers: ["Podfile"], ecosystem: .swift),
        ProjectArtifact(folder: ".venv", markers: python, ecosystem: .python, proof: .file("pyvenv.cfg")),
        ProjectArtifact(folder: "venv", markers: python, ecosystem: .python, proof: .file("pyvenv.cfg")),
        ProjectArtifact(folder: "vendor", markers: ["composer.json"], ecosystem: .php, proof: .file("autoload.php")),
    ]
}
