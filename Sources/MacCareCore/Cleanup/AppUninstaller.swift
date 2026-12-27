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

/// Something an app keeps outside of itself.
public struct AppLeftover: Sendable, Equatable, Identifiable {
    public let path: String
    public let size: Int64
    /// It carries the ID or exact name of the app. Otherwise it only looks like it, and the user has to decide.
    public var isCertain = true
    /// Only an administrator can remove it, which MacCare never is. Finder asks for the password.
    public var needsAdministrator = false

    public var id: String { path }
}

/// Removes an app together with the settings, caches and other files it keeps elsewhere.
/// Everything goes to the Trash. What only looks like a file of the app is offered, but never chosen for the user.
public struct AppUninstaller: Sendable {
    let homeDirectory: String
    let applicationFolders: [String]
    /// The bundle ID of this app, which must not remove itself.
    let ownBundleID: String?
    var isRunning: @Sendable (_ bundleID: String) -> Bool = { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
    var systemLibrary = "/Library"
    var signature: @Sendable (_ app: String) -> AppSignature = AppSignature.read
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

    /// What the app keeps elsewhere, largest first. `installed` are all apps, so files of another one are never taken.
    public func leftovers(of app: InstalledApp, among installed: [InstalledApp]) async -> [AppLeftover] {
        (try? await inCancellableBackground {
            try finder.matches(for: app, among: installed).map { match in
                AppLeftover(path: match.path, size: try DirectorySizer.size(of: match.path), isCertain: match.isCertain, needsAdministrator: !FileManager.default.isDeletableFile(atPath: match.path))
            }.sorted { $0.size > $1.size }
        }) ?? []
    }

    func leftoverPaths(of app: InstalledApp, among installed: [InstalledApp]) -> [String] { finder.matches(for: app, among: installed).map(\.path) }

    private var finder: AppLeftoverFinder { AppLeftoverFinder(homeDirectory: homeDirectory, systemLibrary: systemLibrary, signature: signature) }

    /// No slash, no dots only: nothing that could lead out of the folder it is put in.
    static func isPlainName(_ name: String) -> Bool {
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
