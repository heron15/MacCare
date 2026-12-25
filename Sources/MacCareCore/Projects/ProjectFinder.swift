// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Finds projects by their files. Reads only file names and `package.json`, and runs nothing from the projects.
public struct ProjectFinder: Sendable {
    let roots: [String]
    var maximumDepth = 6

    /// Large or generated folders that never contain a project of the user.
    private static let skipped: Set<String> = ["node_modules", "Pods", "build", "dist", "venv", "vendor", "Library", "target", "Carthage"]

    public init(roots: [String]) { self.roots = roots }

    public func find() async -> [Project] {
        (try? await inBackground { search() }) ?? []
    }

    func search() -> [Project] {
        var projects: [String: Project] = [:]
        for root in roots { search(root, depth: 0, into: &projects) }
        return projects.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func search(_ folder: String, depth: Int, into projects: inout [String: Project]) {
        guard depth <= maximumDepth, !Task.isCancelled else { return }
        let names = Self.names(in: folder)
        let isRepository = names.contains(".git")
        let own = Self.package(at: folder, names: names)
        guard isRepository || !own.isEmpty else {
            for child in Self.folders(in: folder, names: names) { search(child, depth: depth + 1, into: &projects) }
            return
        }
        let nested = Self.folders(in: folder, names: names).flatMap { Self.package(at: $0, names: Self.names(in: $0)) }
            // A Flutter project has an android and an ios folder of its own.
            .filter { package in !(own.contains { $0.kind == .flutter } && ["android", "ios", "macos", "windows", "linux", "web", "example"].contains(package.name)) }
        projects[folder] = Project(path: folder, isRepository: isRepository, packages: own + nested)
    }

    private static func names(in folder: String) -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [])
    }

    private static func folders(in folder: String, names: Set<String>) -> [String] {
        names.filter { !$0.hasPrefix(".") && !skipped.contains($0) && !$0.contains(".app") }.sorted().compactMap { name in
            let url = URL(fileURLWithPath: folder + "/" + name)
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            return values?.isDirectory == true && values?.isSymbolicLink != true ? url.path : nil
        }
    }

    // MARK: - What a folder contains

    private static func package(at folder: String, names: Set<String>) -> [ProjectPackage] {
        func package(_ kind: ProjectKind, _ commands: [String]) -> ProjectPackage {
            ProjectPackage(path: folder, kind: kind, commands: commands.map(ProjectCommand.init))
        }
        var packages: [ProjectPackage] = []
        if names.contains("pubspec.yaml") { packages.append(package(.flutter, ["flutter run", "flutter pub get", "flutter test", "flutter build apk"])) }
        if names.contains("package.json") {
            let manifest = PackageManifest(folder: folder)
            let isNext = names.contains { $0.hasPrefix("next.config.") }
            packages.append(package(isNext ? .nextJS : manifest?.kind ?? .node, nodeCommands(manifest, names: names)))
        }
        if names.contains("manage.py") { packages.append(package(.python, ["python3 manage.py runserver", "python3 manage.py migrate"])) }
        else if names.contains("pyproject.toml") || names.contains("requirements.txt") { packages.append(package(.python, [])) }
        if names.contains("go.mod") { packages.append(package(.go, ["go run .", "go test ./..."])) }
        if names.contains("Cargo.toml") { packages.append(package(.rust, ["cargo run", "cargo test"])) }
        if names.contains("composer.json") { packages.append(package(.php, names.contains("artisan") ? ["php artisan serve", "php artisan migrate"] : ["composer install"])) }
        if names.contains("Gemfile") { packages.append(package(.ruby, names.contains("bin") ? ["bin/rails server"] : ["bundle install"])) }
        if names.contains("gradlew") { packages.append(package(.java, ["./gradlew build"])) } else if names.contains("pom.xml") { packages.append(package(.java, ["mvn package"])) }
        if names.contains("Package.swift") { packages.append(package(.swift, ["swift build", "swift test"])) }
        else if names.contains(where: { $0.hasSuffix(".xcodeproj") }) { packages.append(package(.swift, [])) }
        return packages
    }

    /// The scripts of a `package.json`, started with the package manager the project uses.
    private static func nodeCommands(_ manifest: PackageManifest?, names: Set<String>) -> [String] {
        let manager = if names.contains("pnpm-lock.yaml") { "pnpm" } else if names.contains("yarn.lock") { "yarn" }
            else if names.contains("bun.lock") || names.contains("bun.lockb") { "bun" } else { "npm" }
        // Script names come from a file, so only plain ones are offered.
        let runnable = (manifest?.scripts ?? []).filter { $0.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9:._-]*/) != nil }
        let first = ["dev", "start", "build", "test", "lint"]
        let sorted = first.filter(runnable.contains) + runnable.filter { !first.contains($0) }.sorted()
        return sorted.map { "\(manager) run \($0)" } + ["\(manager) install"]
    }
}

/// Reads the state of a repository without changing it and without using the network.
public struct GitClient: Sendable {
    let executable: String?

    public init() {
        // `/usr/bin/git` would offer to install Apple's tools when they are missing.
        executable = [
            "/opt/homebrew/bin/git", "/usr/local/bin/git", "/Library/Developer/CommandLineTools/usr/bin/git",
            "/Applications/Xcode.app/Contents/Developer/usr/bin/git",
        ].first(where: FileManager.default.isExecutableFile)
    }

    /// Whether Git ignores the folder and has no file of it. False outside a repository.
    func ignores(_ name: String, in folder: String) -> Bool {
        guard let executable else { return false }
        func git(_ arguments: String...) -> String? {
            try? CommandRunner.run(executable, ["--no-optional-locks", "-c", "core.fsmonitor=false", "-C", folder] + arguments, timeout: 20)
        }
        // `check-ignore` fails when the folder is not ignored.
        return git("check-ignore", "-q", "--", name) != nil && git("ls-files", "--", name) == ""
    }

    public func status(of path: String) async -> GitStatus? {
        guard let executable else { return nil }
        return try? await inBackground {
            // A repository can name a program to run as its file monitor. That must not happen just by looking.
            let arguments = ["--no-optional-locks", "-c", "core.fsmonitor=false", "-C", path, "status", "--porcelain=v2", "--branch"]
            return GitStatus(parsing: try CommandRunner.run(executable, arguments, timeout: 20))
        }
    }
}
