// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import MacCareCore

/// Uses made-up files in a temporary home. Nothing of the user is read or moved.
struct LargeFileTests {
    private let home: TemporaryHome
    private let megabyte = 1_000_000

    init() throws { home = try TemporaryHome() }

    private var finder: LargeFileFinder {
        var finder = LargeFileFinder(homeDirectory: home.path)
        finder.moveToTrash = { try FileManager.default.removeItem(at: $0) }
        return finder
    }

    @Test func findsLargeFilesAndLeavesToolFoldersAlone() async throws {
        try home.file("Downloads/movie.mp4", bytes: 3 * megabyte)
        try home.file("Downloads/installer.dmg", bytes: 2 * megabyte)
        try home.file("Downloads/note.txt", bytes: 100)
        try home.file("Library/Caches/big.bin", bytes: 3 * megabyte)
        try home.file(".config/big.bin", bytes: 3 * megabyte)
        try home.file("Downloads/.hidden.bin", bytes: 3 * megabyte)
        try home.file("work/app/node_modules/pkg/big.node", bytes: 3 * megabyte)
        try home.file("Pictures/Photos.photoslibrary/originals/1.heic", bytes: 3 * megabyte)
        try home.file("Apps/Tool.app/Contents/MacOS/Tool", bytes: 3 * megabyte)
        let found = try await finder.scan(home.path, minimumSize: Int64(megabyte))
        #expect(found.map { $0.path.lastPathComponent } == ["movie.mp4", "installer.dmg"])
        #expect(found.allSatisfy { $0.size >= 2_000_000 })
    }

    @Test func searchesOnlyTheUsersOwnFolders() async throws {
        try home.folder("Downloads")
        try home.link("Linked", to: "/usr")
        #expect(finder.canSearch(home.path + "/Downloads"))
        #expect(!finder.canSearch(home.path + "/Library"))
        #expect(!finder.canSearch("/usr"))
        #expect(!finder.canSearch(home.path + "/Linked"))
        await #expect(throws: (any Error).self) { try await finder.scan("/usr", minimumSize: 1) }
    }

    @Test func removesOnlyWhatWasFound() async throws {
        let movie = try home.file("Downloads/movie.mp4", bytes: megabyte)
        let outside = try home.file("Documents/keep.pdf", bytes: megabyte)
        let folder = try home.folder("Downloads/folder")
        try home.link("Downloads/link.pdf", to: outside)
        let targets = [movie, outside, folder, home.path + "/Downloads/link.pdf", home.path + "/Downloads/../Documents/keep.pdf", home.path + "/Downloads/gone.bin"]
            .map { LargeFile(path: $0, size: 10, date: .now) }
        let completed = Counter()
        let report = await finder.remove(targets, foundIn: home.path + "/Downloads") { completed.set($0) }
        #expect(report.removedPaths == [movie])
        #expect(report.failures.count == 5)
        #expect(completed.value == 6)
        #expect(!home.exists("Downloads/movie.mp4"))
        #expect(home.exists("Documents/keep.pdf"))
        #expect(home.exists("Downloads/folder"))
    }

    @Test func stopsWhenCancelled() async throws {
        for index in 0..<3000 { try home.file("Downloads/\(index / 100)/\(index).txt") }
        let finder = finder
        let path = home.path
        let scan = Task { try await finder.scan(path, minimumSize: 1) }
        scan.cancel()
        await #expect(throws: CancellationError.self) { try await scan.value }
    }
}

struct AppUninstallerTests {
    private let home: TemporaryHome
    private let id = "com.example.notes"

    init() throws { home = try TemporaryHome() }

    private func uninstaller(running: Set<String> = [], ownBundleID: String? = "local.maccare.app", signatures: [String: AppSignature] = [:]) -> AppUninstaller {
        var uninstaller = AppUninstaller(homeDirectory: home.path, applicationFolders: [home.path + "/Applications"], ownBundleID: ownBundleID)
        uninstaller.isRunning = { running.contains($0) }
        uninstaller.systemLibrary = home.path + "/System Library"
        uninstaller.signature = { signatures[($0 as NSString).lastPathComponent] ?? AppSignature() }
        uninstaller.moveToTrash = { try FileManager.default.removeItem(at: $0) }
        return uninstaller
    }

    @discardableResult
    private func makeApp(_ name: String, id: String, version: String = "1.0") throws -> InstalledApp {
        let info: [String: Any] = ["CFBundleIdentifier": id, "CFBundleShortVersionString": version]
        let path = try home.folder("Applications/\(name).app/Contents")
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: URL(fileURLWithPath: path + "/Info.plist"))
        try home.file("Applications/\(name).app/Contents/MacOS/\(name)", bytes: 4000)
        return InstalledApp(path: home.path + "/Applications/\(name).app", bundleID: id, version: version)
    }

    @Test func listsAppsButNotItself() async throws {
        try makeApp("Notes", id: id, version: "2.1")
        try makeApp("MacCare", id: "local.maccare.app")
        try home.folder("Applications/Broken.app")
        try home.link("Applications/Linked.app", to: home.path + "/Applications/Notes.app")
        let apps = await uninstaller().apps()
        #expect(apps.map(\.name) == ["Notes"])
        #expect(apps.first?.version == "2.1")
        #expect(await uninstaller().size(of: apps[0]) > 0)
    }

    @Test func findsWhatTheAppLeftBehind() throws {
        let app = try makeApp("Notes", id: id)
        let helper = try makeApp("Notes Helper", id: id + ".helper")
        try home.file("Library/Application Support/\(id)/data.db")
        try home.file("Library/Application Support/Notes/settings.json")
        try home.file("Library/Caches/\(id)/cache.bin")
        try home.file("Library/Preferences/\(id).plist")
        try home.file("Library/Preferences/\(id).sync.plist")
        try home.file("Library/Preferences/\(id).helper.plist")
        try home.file("Library/Preferences/com.example.notesapp.plist")
        try home.file("Library/Preferences/com.example.other.plist")
        try home.file("Library/Application Support/Notes Pro/keep.json")
        try home.folder("Library/Logs")
        try home.link("Library/Logs/Notes", to: home.path + "/Library/Preferences")
        let found = uninstaller().leftoverPaths(of: app, among: [app, helper]).map { String($0.dropFirst(home.path.count + 9)) }
        #expect(Set(found) == [
            "Application Support/\(id)", "Application Support/Notes", "Caches/\(id)", "Preferences/\(id).plist", "Preferences/\(id).sync.plist",
        ])
    }

    /// Visual Studio Code keeps its data in a folder called `Code`.
    @Test func findsFoldersUnderTheNameTheAppGivesItself() throws {
        let info: [String: Any] = ["CFBundleIdentifier": "com.example.editor", "CFBundleName": "Code"]
        let path = try home.folder("Applications/Example Editor.app/Contents")
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: URL(fileURLWithPath: path + "/Info.plist"))
        try home.file("Library/Application Support/Code/settings.json")
        let uninstaller = uninstaller()
        let app = try #require(AppUninstaller.read(home.path + "/Applications/Example Editor.app"))
        #expect(uninstaller.leftoverPaths(of: app, among: [app]) == [home.path + "/Library/Application Support/Code"])
        // Another app with that very name owns the folder.
        let other = try makeApp("Code", id: "com.example.code")
        #expect(uninstaller.leftoverPaths(of: app, among: [app, other]).isEmpty)
    }

    /// Paths below the home folder, by whether they surely belong to the app.
    private func found(_ app: InstalledApp, among apps: [InstalledApp], signatures: [String: AppSignature] = [:]) async -> [String: Bool] {
        let leftovers = await uninstaller(signatures: signatures).leftovers(of: app, among: apps)
        return Dictionary(uniqueKeysWithValues: leftovers.map { (String($0.path.dropFirst(home.path.count + 1)), $0.isCertain) })
    }

    @Test func findsSharedContainers() async throws {
        let app = try makeApp("Notes", id: id)
        let sister = try makeApp("Tasks", id: "com.example.tasks")
        for name in ["group.\(id)", "TEAM123456.group.\(id).widget", "group.example.family", "group.example.all", "TEAM123456.group.com.example.tasks", "TEAM123456.old", "group.com.apple.notes", "group.other"] {
            try home.file("Library/Group Containers/\(name)/data")
        }
        let signatures = [
            "Notes.app": AppSignature(team: "TEAM123456", groups: ["group.example.family", "group.example.all"]),
            "Tasks.app": AppSignature(team: "TEAM123456", groups: ["group.example.all"]),
        ]
        #expect(await found(app, among: [app, sister], signatures: signatures) == [
            "Library/Group Containers/group.\(id)": true, "Library/Group Containers/TEAM123456.group.\(id).widget": true, "Library/Group Containers/group.example.family": false,
        ])
        // Without the sister, nobody else can own what carries the team.
        #expect(await found(app, among: [app], signatures: signatures).keys.contains("Library/Group Containers/TEAM123456.old"))
    }

    @Test func findsWhatAnInstallerPutThereForAllUsers() async throws {
        let app = try makeApp("Notes", id: id)
        try home.file("Applications/Notes.app/Contents/Library/LaunchServices/com.example.netd")
        try home.file("System Library/PrivilegedHelperTools/com.example.netd")
        try home.file("System Library/LaunchDaemons/com.example.netd.plist")
        try home.file("System Library/LaunchDaemons/com.example.other.plist")
        try home.file("System Library/Preferences/\(id).plist")
        try home.file("System Library/Application Support/Notes/data")
        try home.folder("System Library/LaunchAgents")
        let start = ["Label": "org.unrelated.name", "ProgramArguments": [app.path + "/Contents/MacOS/Notes", "--agent"]] as [String: Any]
        try PropertyListSerialization.data(fromPropertyList: start, format: .xml, options: 0).write(to: URL(fileURLWithPath: home.path + "/System Library/LaunchAgents/org.unrelated.name.plist"))
        #expect(await found(app, among: [app]) == [
            "System Library/PrivilegedHelperTools/com.example.netd": true, "System Library/LaunchDaemons/com.example.netd.plist": true,
            "System Library/Preferences/\(id).plist": true, "System Library/LaunchAgents/org.unrelated.name.plist": true, "System Library/Application Support/Notes": false,
            "System Library/LaunchDaemons/com.example.other.plist": false,
        ])
        // It can as well belong to another app of the same maker.
        let sister = try makeApp("Tasks", id: "com.example.tasks")
        #expect(await found(app, among: [app, sister])["System Library/LaunchDaemons/com.example.other.plist"] == nil)
    }

    @Test func marksWhatOnlyAnAdministratorCanRemove() async throws {
        let app = try makeApp("Notes", id: id)
        try home.file("System Library/LaunchDaemons/\(id).plist")
        let folder = home.path + "/System Library/LaunchDaemons"
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder) }
        #expect(await uninstaller().leftovers(of: app, among: [app]).map(\.needsAdministrator) == [true])
    }

    @Test func findsTheFolderOfTheAppBelowTheOneOfItsMaker() async throws {
        let chrome = try makeApp("Google Chrome", id: "com.google.Chrome")
        let studio = try makeApp("Android Studio", id: "com.google.android.studio")
        for name in ["Chrome", "Chrome for Testing", "AndroidStudio2026.1.3", "GoogleUpdater"] { try home.file("Library/Application Support/Google/\(name)/data") }
        #expect(await found(chrome, among: [chrome, studio]) == ["Library/Application Support/Google/Chrome": false])
        #expect(await found(studio, among: [chrome, studio]) == ["Library/Application Support/Google/AndroidStudio2026.1.3": false])
    }

    @Test func findsHiddenFoldersButNeverKeys() async throws {
        let app = try makeApp("Visual Studio Code", id: "com.microsoft.VSCode")
        for name in [".vscode/extensions", ".vscode-server/data", ".config/VSCode/settings", ".ssh/id"] { try home.file(name) }
        #expect(await found(app, among: [app]) == [".vscode": false, ".config/VSCode": false])
        let shell = try makeApp("SSH", id: "com.example.ssh")
        #expect(await found(shell, among: [app, shell]).isEmpty)
    }

    @Test func leavesFoldersThatTwoAppsCouldOwn() async throws {
        let app = try makeApp("Bee Keeper", id: "com.example.bee")
        let other = try makeApp("BeeKeeper", id: "org.other.hive")
        try home.file("Library/Application Support/bee-keeper/data")
        #expect(await found(app, among: [app]) == ["Library/Application Support/bee-keeper": false])
        #expect(await found(app, among: [app, other]).isEmpty)
    }

    /// Notes must not take the files of the app it belongs to, nor lose its own to it.
    @Test func tellsAnAppAndItsPartApart() async throws {
        let app = try makeApp("Notes", id: id)
        let part = try makeApp("Notes Part", id: id + ".part")
        try home.file("Library/Preferences/\(id).plist")
        try home.file("Library/Preferences/\(id).part.plist")
        #expect(await found(app, among: [app, part]) == ["Library/Preferences/\(id).plist": true])
        #expect(await found(part, among: [app, part]) == ["Library/Preferences/\(id).part.plist": true])
    }

    @Test func keepsFilesASecondCopyStillUses() throws {
        let app = try makeApp("Notes", id: id)
        let copy = try makeApp("Notes Beta", id: id)
        try home.file("Library/Preferences/\(id).plist")
        #expect(uninstaller().leftoverPaths(of: app, among: [app, copy]).isEmpty)
    }

    @Test func neverTakesSharedFoldersOfAMaker() throws {
        let app = try makeApp("Google", id: "com.google.something")
        try home.file("Library/Application Support/Google/Chrome/profile")
        #expect(uninstaller().leftoverPaths(of: app, among: [app]).isEmpty)
    }

    @Test func removesTheAppAndTheChosenFiles() async throws {
        let app = try makeApp("Notes", id: id)
        let preferences = try home.file("Library/Preferences/\(id).plist", bytes: 100)
        let cache = try home.file("Library/Caches/\(id)/cache.bin", bytes: 100)
        let foreign = try home.file("Library/Preferences/com.example.other.plist", bytes: 100)
        let chosen = [preferences, foreign].map { AppLeftover(path: $0, size: 100) }
        let report = await uninstaller().remove(app, leftovers: chosen, among: [app])
        #expect(report.removedPaths == [app.path, preferences])
        #expect(report.failures.map(\.path) == [foreign])
        #expect(!home.exists("Applications/Notes.app"))
        #expect(FileManager.default.fileExists(atPath: cache))
        #expect(FileManager.default.fileExists(atPath: foreign))
    }

    @Test func leavesEverythingWhenTheAppIsOpen() async throws {
        let app = try makeApp("Notes", id: id)
        let preferences = try home.file("Library/Preferences/\(id).plist")
        let report = await uninstaller(running: [id]).remove(app, leftovers: [AppLeftover(path: preferences, size: 1)], among: [app])
        #expect(report.removedPaths.isEmpty)
        #expect(report.failures.map(\.path) == [app.path])
        #expect(home.exists("Applications/Notes.app"))
        #expect(FileManager.default.fileExists(atPath: preferences))
    }

    @Test func refusesAppsItDidNotList() throws {
        let app = try makeApp("Notes", id: id)
        let uninstaller = uninstaller()
        #expect(throws: (any Error).self) { try uninstaller.validate(InstalledApp(path: "/Applications/Safari.app", bundleID: "com.apple.Safari", version: nil)) }
        // The app at this place was replaced by another one since the list was made.
        #expect(throws: (any Error).self) { try uninstaller.validate(InstalledApp(path: app.path, bundleID: "com.example.changed", version: nil)) }
        #expect(throws: (any Error).self) { try self.uninstaller(ownBundleID: id).validate(app) }
        try uninstaller.validate(app)
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = 0

    var value: Int { lock.withLock { stored } }
    func set(_ value: Int) { lock.withLock { stored = value } }
}
