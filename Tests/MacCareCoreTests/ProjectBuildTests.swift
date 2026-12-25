// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import MacCareCore

struct ProjectBuildTests {
    private let home: TemporaryHome
    private let big = 2_000_000
    private var roots: [String] { [home.path + "/Code"] }

    init() throws { home = try TemporaryHome() }

    private func makeService(activity: ActivitySnapshot = ActivitySnapshot()) -> CleanupService {
        var service = CleanupService(homeDirectory: home.path, rules: CleanupCatalog.rules)
        service.activity = { activity }
        service.moveToTrash = { try FileManager.default.removeItem(at: $0) }
        return service
    }

    private func scan(_ kind: ProjectKind, _ service: CleanupService? = nil) async -> [ProjectBuild] {
        var builds: [ProjectBuild] = []
        for await build in (service ?? makeService()).scanProjects(of: kind, projectRoots: roots) { builds.append(build) }
        return builds.sorted { $0.name < $1.name }
    }

    private func git(_ folder: String, _ arguments: String...) throws {
        let executable = try #require(GitClient().executable)
        _ = try CommandRunner.run(executable, ["-C", home.path + "/" + folder] + arguments)
    }

    @Test func nativeFoldersBelongToTheFlutterApp() async throws {
        try home.file("Code/app/pubspec.yaml")
        try home.file("Code/app/build/app.apk", bytes: big)
        try home.file("Code/app/.dart_tool/a", bytes: big)
        try home.file("Code/app/ios/Podfile")
        try home.file("Code/app/ios/Pods/a", bytes: big)
        try home.file("Code/app/android/settings.gradle.kts")
        try home.file("Code/app/android/.gradle/a", bytes: big)

        let builds = await scan(.flutter)
        #expect(builds.map(\.name) == [".dart_tool", "android/.gradle", "build", "ios/Pods"])
        #expect(Set(builds.map(\.projectPath)) == [home.path + "/Code/app"])
        #expect(builds.filter(\.needsInstall).map(\.name) == ["ios/Pods"])
        #expect(await scan(.java).isEmpty)
        #expect(await scan(.swift).isEmpty)
    }

    @Test func javaScriptProjectsAreSplitByFramework() async throws {
        for (name, dependency) in [("site", "next"), ("panel", "react"), ("api", "express")] {
            try home.write("Code/\(name)/package.json", #"{"dependencies":{"\#(dependency)":"1","react":"1"}}"#)
            try home.file("Code/\(name)/node_modules/a", bytes: big)
        }
        try home.write("Code/api/package.json", #"{"dependencies":{"express":"1"}}"#)
        #expect(await scan(.nextJS).map(\.projectPath.lastPathComponent) == ["site"])
        #expect(await scan(.react).map(\.projectPath.lastPathComponent) == ["panel"])
        #expect(await scan(.node).map(\.projectPath.lastPathComponent) == ["api"])
    }

    @Test func monorepoIsOneProject() async throws {
        try home.write("Code/shop/package.json", #"{"workspaces":["apps/*"]}"#)
        try home.file("Code/shop/node_modules/a", bytes: big)
        try home.write("Code/shop/apps/web/package.json", #"{"dependencies":{"next":"1"}}"#)
        try home.file("Code/shop/apps/web/.next/a", bytes: big)
        try home.write("Code/shop/packages/ui/package.json", #"{"dependencies":{"react":"1"}}"#)
        try home.file("Code/shop/packages/ui/node_modules/a", bytes: big)

        let builds = await scan(.nextJS)
        #expect(builds.map(\.name) == ["apps/web/.next", "node_modules", "packages/ui/node_modules"])
        #expect(Set(builds.map(\.projectPath)) == [home.path + "/Code/shop"])
        #expect(await scan(.react).isEmpty)
        #expect(await scan(.node).isEmpty)
    }

    /// `build`, `dist` and `out` may hold somebody's own code.
    @Test func sharedNamesNeedProofFromGit() async throws {
        for name in ["ignored", "tracked", "unknown"] {
            try home.write("Code/\(name)/package.json", "{}")
            try home.file("Code/\(name)/dist/a", bytes: big)
        }
        for name in ["ignored", "tracked"] { try git("Code/\(name)", "init") }
        try home.write("Code/ignored/.gitignore", "dist/\n")
        try home.write("Code/tracked/.gitignore", "dist/\n")
        try git("Code/tracked", "add", "-f", "dist/a")
        #expect(await scan(.node).map(\.projectPath.lastPathComponent) == ["ignored"])

        // Also refused right before the removal, when the folder became source code since the scan.
        let found = await scan(.node).map(\.item)
        try git("Code/ignored", "add", "-f", "dist/a")
        let report = await makeService().remove(found, projectRoots: roots)
        #expect(report.removedPaths.isEmpty && report.failures.count == 1)
        #expect(home.exists("Code/ignored/dist/a"))
    }

    @Test func otherToolsNeedTheirOwnFileInside() async throws {
        for (folder, marker, proof) in [("py/.venv", "requirements.txt", "pyvenv.cfg"), ("php/vendor", "composer.json", "autoload.php"), ("rs/target", "Cargo.toml", "CACHEDIR.TAG")] {
            for name in ["real", "fake"] {
                try home.file("Code/\(name)-\(folder.deletingLastPathComponent)/\(marker)")
                try home.file("Code/\(name)-\(folder)/a", bytes: big)
            }
            try home.file("Code/real-\(folder)/\(proof)")
        }
        #expect(await scan(.python).map(\.projectPath.lastPathComponent) == ["real-py"])
        #expect(await scan(.php).map(\.projectPath.lastPathComponent) == ["real-php"])
        #expect(await scan(.rust).map(\.projectPath.lastPathComponent) == ["real-rs"])
    }

    @Test func removesOnlyTheGeneratedFolders() async throws {
        try home.file("Code/app/pubspec.yaml")
        try home.file("Code/app/lib/main.dart")
        try home.file("Code/app/build/a", bytes: big)
        let service = makeService()
        let report = await service.remove(await scan(.flutter, service).map(\.item), projectRoots: roots)
        #expect(report.failures.isEmpty && report.removedPaths == [home.path + "/Code/app/build"])
        #expect(!home.exists("Code/app/build"))
        #expect(home.exists("Code/app/lib/main.dart") && home.exists("Code/app/pubspec.yaml"))
    }

    /// `flutter run` works in the app folder, but uses `ios/Pods` too.
    @Test func runningProjectKeepsAllItsFolders() async throws {
        try home.file("Code/app/pubspec.yaml")
        try home.file("Code/app/ios/Podfile")
        try home.file("Code/app/ios/Pods/a", bytes: big)
        let builds = await scan(.flutter, makeService(activity: ActivitySnapshot(workingDirectories: [home.path + "/Code/app"])))
        #expect(builds.map(\.item.blockedReason) == ["Project is running"])
    }
}
