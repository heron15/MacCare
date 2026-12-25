// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import CoreServices
import Foundation

/// An app the user can remove.
public struct InstalledApp: Sendable, Equatable, Identifiable {
    public let path: String
    public let bundleID: String
    public let version: String?
    /// The name the app gives itself, when it differs from its file name. Visual Studio Code calls itself `Code`, and names its folders so.
    var ownName: String?

    public var id: String { path }
    public var name: String { ((path as NSString).lastPathComponent as NSString).deletingPathExtension }

    init(path: String, bundleID: String, version: String?, ownName: String? = nil) {
        self.path = path
        self.bundleID = bundleID
        self.version = version
        self.ownName = ownName
    }
}

/// Something an app left in the user's Library.
public struct AppLeftover: Sendable, Equatable, Identifiable {
    public let path: String
    public let size: Int64

    public var id: String { path }
}

/// Removes an app together with the settings, caches and other files it keeps in the Library.
/// Everything goes to the Trash. Only files named exactly after the app are ever offered.
public struct AppUninstaller: Sendable {
    let homeDirectory: String
    let applicationFolders: [String]
    /// The bundle ID of this app, which must not remove itself.
    let ownBundleID: String?
    var isRunning: @Sendable (_ bundleID: String) -> Bool = { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
    var moveToTrash: @Sendable (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }

    public init() {
        self.init(homeDirectory: NSHomeDirectory(), applicationFolders: ["/Applications", NSHomeDirectory() + "/Applications"], ownBundleID: Bundle.main.bundleIdentifier)
    }

    init(homeDirectory: String, applicationFolders: [String], ownBundleID: String?) {
        self.homeDirectory = homeDirectory
        self.applicationFolders = applicationFolders
        self.ownBundleID = ownBundleID
    }

    // MARK: - Finding

    /// Apps in the Applications folders. Apps that are part of macOS are not there, and cannot be removed anyway.
    public func apps() async -> [InstalledApp] {
        (try? await inBackground { find() }) ?? []
    }

    func find() -> [InstalledApp] {
        let manager = FileManager.default
        return applicationFolders.flatMap { folder in
            ((try? manager.contentsOfDirectory(atPath: folder)) ?? []).filter { $0.hasSuffix(".app") }.compactMap { name -> InstalledApp? in
                let path = folder + "/" + name
                guard let app = Self.read(path), app.bundleID != ownBundleID, manager.isDeletableFile(atPath: path) else { return nil }
                return app
            }
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func read(_ path: String) -> InstalledApp? {
        var info = stat()
        // A link in the Applications folder is not the app itself.
        guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
              let data = FileManager.default.contents(atPath: path + "/Contents/Info.plist"),
              let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let bundleID = list["CFBundleIdentifier"] as? String, isPlainName(bundleID) else { return nil }
        return InstalledApp(path: path, bundleID: bundleID, version: list["CFBundleShortVersionString"] as? String, ownName: list["CFBundleName"] as? String)
    }

    public func size(of app: InstalledApp) async -> Int64 {
        (try? await inCancellableBackground { try DirectorySizer.size(of: app.path) }) ?? 0
    }

    /// When the app was last opened, as Finder knows it.
    public func lastUsed(_ app: InstalledApp) async -> Date? {
        try? await inBackground {
            guard let item = MDItemCreate(nil, app.path as CFString) else { return nil }
            return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
        }
    }

    /// What the app keeps in the Library, largest first. `installed` are all apps, so files of another one are never taken.
    public func leftovers(of app: InstalledApp, among installed: [InstalledApp]) async -> [AppLeftover] {
        (try? await inCancellableBackground {
            try leftoverPaths(of: app, among: installed).map { AppLeftover(path: $0, size: try DirectorySizer.size(of: $0)) }.sorted { $0.size > $1.size }
        }) ?? []
    }

    func leftoverPaths(of app: InstalledApp, among installed: [InstalledApp]) -> [String] {
        let id = app.bundleID
        let others = Set(installed.filter { $0.path != app.path }.map(\.bundleID))
        // A second copy of the app uses the same files.
        guard !others.contains(id) else { return [] }
        let library = homeDirectory + "/Library"
        let manager = FileManager.default

        var paths = [
            "Application Support/\(id)", "Caches/\(id)", "Preferences/\(id).plist", "Saved Application State/\(id).savedState",
            "HTTPStorages/\(id)", "HTTPStorages/\(id).binarycookies", "WebKit/\(id)", "Logs/\(id)", "Containers/\(id)",
            "Application Scripts/\(id)", "Cookies/\(id).binarycookies", "LaunchAgents/\(id).plist",
        ]
        // Apple's own apps share folders with macOS, so those are only found by their ID.
        // A name that another installed app also carries could be that app's folder, so it is left alone.
        let otherNames = Set(installed.filter { $0.path != app.path }.flatMap { [$0.name, $0.ownName].compactMap(\.self) }.map { $0.lowercased() })
        var names: [String] = []
        for name in [app.name, app.ownName].compactMap(\.self) where !names.contains(name) {
            let lowercased = name.lowercased()
            if !id.hasPrefix("com.apple."), Self.isPlainName(name), name.count >= 3, !Self.sharedNames.contains(lowercased), !otherNames.contains(lowercased) {
                names.append(name)
            }
        }
        for name in names { paths += ["Application Support/\(name)", "Caches/\(name)", "Logs/\(name)"] }
        // Helpers of the app, such as `com.example.app.helper.plist`. A longer ID can also be another app, which keeps its files.
        for folder in ["Preferences", "Preferences/ByHost", "Caches", "LaunchAgents", "Application Scripts", "Containers"] {
            for name in (try? manager.contentsOfDirectory(atPath: library + "/" + folder)) ?? [] where name.hasPrefix(id + ".") {
                let isOfOtherApp = others.contains { name == $0 || name.hasPrefix($0 + ".") }
                if !isOfOtherApp, !paths.contains(folder + "/" + name) { paths.append(folder + "/" + name) }
            }
        }
        return paths.map { library + "/" + $0 }.filter { path in
            var info = stat()
            return lstat(path, &info) == 0 && info.st_mode & S_IFMT != S_IFLNK
        }
    }

    /// Folder names that several apps of one maker share.
    private static let sharedNames: Set<String> = ["google", "microsoft", "adobe", "apple", "jetbrains", "mozilla", "steam", "electron", "java", "python", "node"]

    /// No slash, no dots only: nothing that could lead out of the folder it is put in.
    private static func isPlainName(_ name: String) -> Bool {
        !name.isEmpty && !name.contains("/") && !name.contains("\0") && name != "." && name != ".."
    }

    // MARK: - Removing

    /// Moves the app and the chosen files to the Trash. Each one is checked again just before.
    public func remove(_ app: InstalledApp, leftovers: [AppLeftover], among installed: [InstalledApp]) async -> CleanupReport {
        await Task.detached(priority: .userInitiated) {
            var report = CleanupReport()
            let allowed = Set(leftoverPaths(of: app, among: installed))
            let appSize = (try? DirectorySizer.size(of: app.path)) ?? 0
            do {
                try validate(app)
                try moveToTrash(URL(fileURLWithPath: app.path))
                report.removedPaths.insert(app.path)
                report.trashedBytes += appSize
            } catch {
                // The app stays, so its files must stay too.
                report.failures.append(.init(path: app.path, message: Self.message(for: error)))
                return report
            }
            for leftover in leftovers {
                do {
                    guard allowed.contains(leftover.path) else { throw DeletionError.notCovered }
                    let parent = leftover.path.deletingLastPathComponent
                    guard DeletionGuard.realPath(parent) == parent else { throw DeletionError.symbolicLink }
                    try moveToTrash(URL(fileURLWithPath: leftover.path))
                    report.removedPaths.insert(leftover.path)
                    report.trashedBytes += leftover.size
                } catch {
                    report.failures.append(.init(path: leftover.path, message: Self.message(for: error)))
                }
            }
            return report
        }.value
    }

    func validate(_ app: InstalledApp) throws {
        guard applicationFolders.contains(app.path.deletingLastPathComponent), app.path.hasSuffix(".app"),
              let current = Self.read(app.path), current.bundleID == app.bundleID, app.bundleID != ownBundleID else { throw DeletionError.notCovered }
        if isRunning(app.bundleID) { throw DeletionError.inUse("Quit \(app.name) first") }
    }

    private static func message(for error: Error) -> String {
        let code = (error as? CocoaError)?.code
        return code == .fileWriteNoPermission || code == .fileReadNoPermission
            ? "macOS did not allow it. Apps from the App Store and protected folders may need you to do it in Finder, or Full Disk Access for MacCare."
            : error.localizedDescription
    }
}
