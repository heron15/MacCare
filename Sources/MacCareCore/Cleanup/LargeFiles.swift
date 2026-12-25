// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Darwin
import Foundation

/// A single file that takes a lot of space.
public struct LargeFile: Sendable, Equatable, Identifiable {
    public let path: String
    /// Space used on disk.
    public let size: Int64
    /// When its content last changed.
    public let date: Date

    public var id: String { path }
}

/// Finds the largest files in a folder of the user and moves chosen ones to the Trash.
/// Looks only at file names and sizes, never at content.
public struct LargeFileFinder: Sendable {
    /// More would not be looked through by anyone.
    static let maximumResults = 2000

    /// Folders that belong to an app or a tool, which the Storage page and the app itself look after.
    static let skippedFolders: Set<String> = ["node_modules", "Pods"]
    /// Folders that Finder shows as one file. Taking a file out of them breaks them.
    static let packageExtensions: Set<String> = [
        "app", "bundle", "framework", "plugin", "kext", "appex", "xcodeproj", "xcworkspace", "xcarchive", "xcassets", "dsym", "lproj", "playground",
        "photoslibrary", "musiclibrary", "tvlibrary", "imovielibrary", "theater", "fcpbundle", "logicx", "band", "aplibrary", "migratedphotolibrary",
        "pages", "numbers", "key", "rtfd", "sparsebundle", "backupbundle", "vmwarevm", "pvm", "utm", "docker",
    ]

    let homeDirectory: String
    var moveToTrash: @Sendable (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }

    public init() { self.init(homeDirectory: NSHomeDirectory()) }

    init(homeDirectory: String) { self.homeDirectory = homeDirectory }

    /// Only folders of the user outside the Library can be searched, because files in there belong to apps.
    public func canSearch(_ folder: String) -> Bool {
        folder.isPath(inside: homeDirectory) && !folder.isPath(inside: homeDirectory + "/Library") && DeletionGuard.realPath(folder) == folder
    }

    // MARK: - Finding

    /// Largest first. Stops when the calling task is cancelled.
    public func scan(_ folder: String, minimumSize: Int64) async throws -> [LargeFile] {
        guard canSearch(folder) else { throw TextToolError("Choose a folder inside your home folder, outside the Library.") }
        return try await inCancellableBackground { try find(in: folder, minimumSize: minimumSize) }
    }

    func find(in folder: String, minimumSize: Int64) throws -> [LargeFile] {
        guard let cPath = strdup(folder) else { return [] }
        defer { free(cPath) }
        var arguments: [UnsafeMutablePointer<CChar>?] = [cPath, nil]
        // Does not follow links and stays on this disk.
        guard let stream = fts_open(&arguments, FTS_PHYSICAL | FTS_XDEV | FTS_NOCHDIR, nil) else { return [] }
        defer { fts_close(stream) }

        var files: [LargeFile] = []
        var visited = 0
        while let entry = fts_read(stream) {
            visited += 1
            if visited.isMultiple(of: 2048) { try Task.checkCancellation() }
            switch Int32(entry.pointee.fts_info) {
            case FTS_D where entry.pointee.fts_level > 0:
                let name = String(cString: Self.name(of: entry))
                let isLibrary = entry.pointee.fts_level == 1 && name == "Library" && folder == homeDirectory
                if name.hasPrefix(".") || isLibrary || Self.skippedFolders.contains(name) || Self.packageExtensions.contains((name as NSString).pathExtension.lowercased()) {
                    fts_set(stream, entry, FTS_SKIP)
                }
            case FTS_F:
                guard let info = entry.pointee.fts_statp?.pointee else { continue }
                let size = Int64(info.st_blocks) * 512
                // Hidden files, whose name starts with a dot, belong to tools.
                guard size >= minimumSize, Self.name(of: entry).pointee != 0x2E else { continue }
                files.append(LargeFile(
                    path: String(cString: entry.pointee.fts_path), size: size,
                    date: Date(timeIntervalSince1970: TimeInterval(info.st_mtimespec.tv_sec))
                ))
            default:
                continue
            }
        }
        return Array(files.sorted { $0.size > $1.size }.prefix(Self.maximumResults))
    }

    /// The name is stored behind the entry, so it is read in place instead of being copied for every file.
    private static func name(of entry: UnsafeMutablePointer<FTSENT>) -> UnsafePointer<CChar> {
        UnsafeRawPointer(entry).advanced(by: MemoryLayout<FTSENT>.offset(of: \.fts_name)!).assumingMemoryBound(to: CChar.self)
    }

    // MARK: - Removing

    /// Moves the files to the Trash. Every file is checked again just before.
    public func remove(_ files: [LargeFile], foundIn folder: String, progress: @escaping @Sendable (_ completed: Int) -> Void = { _ in }) async -> CleanupReport {
        await Task.detached(priority: .userInitiated) {
            var report = CleanupReport()
            for (index, file) in files.enumerated() {
                do {
                    try validate(file.path, foundIn: folder)
                    try moveToTrash(URL(fileURLWithPath: file.path))
                    report.removedPaths.insert(file.path)
                    report.trashedBytes += file.size
                } catch {
                    report.failures.append(.init(path: file.path, message: error.localizedDescription))
                }
                progress(index + 1)
            }
            return report
        }.value
    }

    /// Only a plain file inside the folder that was searched, reached without any link on the way.
    func validate(_ path: String, foundIn folder: String) throws {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard canSearch(folder), path != folder, path.isPath(inside: folder),
              parts.dropFirst().allSatisfy({ !["", ".", ".."].contains($0) }) else { throw DeletionError.notCovered }
        var info = stat()
        guard lstat(path, &info) == 0 else { throw DeletionError.missing }
        guard info.st_mode & S_IFMT == S_IFREG else { throw DeletionError.notCovered }
        let parent = path.deletingLastPathComponent
        guard DeletionGuard.realPath(parent) == parent else { throw DeletionError.symbolicLink }
    }
}
