// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// One finished or failed rename.
public struct RenameStep: Sendable, Equatable {
    public let from: String
    public let to: String

    var reversed: RenameStep { RenameStep(from: to, to: from) }
}

public struct RenameReport: Sendable {
    public struct Failure: Sendable {
        public let step: RenameStep
        public let message: String

        public var name: String { step.from.lastPathComponent }
    }

    /// In the order they were done.
    public internal(set) var completed: [RenameStep] = []
    public internal(set) var failures: [Failure] = []

    /// The failed steps of an undo, so it can be tried again.
    public var stepsLeftToUndo: [RenameStep] { failures.reversed().map(\.step.reversed) }

    /// Where items are now that had these paths before the renames.
    public func newPaths(of paths: Set<String>) -> Set<String> {
        let names = Dictionary(completed.map { ($0.from, $0.to.lastPathComponent) }) { first, _ in first }
        return Set(paths.map { Self.newPath(of: $0, names: names) })
    }

    /// The folders above can have a new name too.
    private static func newPath(of path: String, names: [String: String]) -> String {
        var old = ""
        return path.split(separator: "/").reduce(into: "") { new, part in
            old += "/" + part
            new += "/" + (names[old] ?? String(part))
        }
    }
}

/// Lists a folder and gives its files new names. Never replaces a file, and never changes what is inside one.
public struct FileRenamer: Sendable {
    /// More could not be checked by anyone before renaming.
    static let maximumItems = 5000
    /// A browser would lose a download whose file gets another name.
    static let unfinishedDownloads: Set<String> = ["crdownload", "download", "part", "partial", "opdownload", "aria2"]

    let homeDirectory: String

    public init() { self.init(homeDirectory: NSHomeDirectory()) }
    init(homeDirectory: String) { self.homeDirectory = homeDirectory }

    /// Folders of the user and other disks. Apps and macOS rely on the names everywhere else.
    func canRename(in folder: String) -> Bool {
        if folder.isPath(inside: homeDirectory) {
            return folder != homeDirectory && !folder.isPath(inside: homeDirectory + "/Library")
        }
        return folder.isPath(inside: "/Volumes") && folder != "/Volumes"
    }

    /// Everything in the folder but hidden files, sorted as in Finder. Apps and other packages count as one file.
    public func items(in folder: String, includesSubfolders: Bool) async throws -> [RenameItem] {
        try await inCancellableBackground { try find(in: folder, includesSubfolders: includesSubfolders) }
    }

    private func find(in folder: String, includesSubfolders: Bool) throws -> [RenameItem] {
        guard let folder = DeletionGuard.realPath(folder) else { throw TextToolError("This folder no longer exists.") }
        guard canRename(in: folder) else {
            throw TextToolError("Choose a folder inside your home folder or on another disk. Files in the Library belong to apps.")
        }
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .creationDateKey]
        // Reports a folder that macOS does not let the app read, which the enumerator below would show as empty.
        _ = try FileManager.default.contentsOfDirectory(atPath: folder)
        var options: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles, .skipsPackageDescendants]
        if !includesSubfolders { options.insert(.skipsSubdirectoryDescendants) }
        guard let files = FileManager.default.enumerator(at: URL(fileURLWithPath: folder, isDirectory: true), includingPropertiesForKeys: Array(keys), options: options) else { return [] }

        var items: [RenameItem] = []
        for case let file as URL in files {
            try Task.checkCancellation()
            if Self.unfinishedDownloads.contains(file.pathExtension.lowercased()) {
                files.skipDescendants()
                continue
            }
            let values = try? file.resourceValues(forKeys: keys)
            let isFolder = values?.isDirectory == true && values?.isPackage != true
            let path = file.path(percentEncoded: false).withoutTrailingSlash
            let parent = path.deletingLastPathComponent
            items.append(RenameItem(path: path, isFolder: isFolder, subfolder: parent == folder ? nil : String(parent.dropFirst(folder.count + 1)),
                created: values?.creationDate ?? .distantPast))
            guard items.count <= Self.maximumItems else {
                throw TextToolError("This folder has more than \(Self.maximumItems.formatted()) items. Choose a smaller one, or leave out its subfolders.")
            }
        }
        return RenameOrder.name.sorted(items)
    }

    /// Carries out the changes that have no problem.
    public func rename(_ changes: [RenameChange]) async -> RenameReport {
        // What is inside a folder comes first, because its path is wrong once the folder has a new name.
        let steps = changes.filter { $0.problem == nil }
            .map { RenameStep(from: $0.item.path, to: $0.item.folder + "/" + $0.newName) }
            .sorted { $0.from.count { $0 == "/" } > $1.from.count { $0 == "/" } }
        return await run(steps)
    }

    /// Gives everything its old name back, last change first.
    public func undo(_ steps: [RenameStep]) async -> RenameReport { await run(steps.reversed().map(\.reversed)) }

    private func run(_ steps: [RenameStep]) async -> RenameReport {
        await Task.detached(priority: .userInitiated) {
            var run = Run(steps: steps, move: move)
            run.start()
            return run.report
        }.value
    }

    private func move(_ step: RenameStep) throws {
        let parent = step.from.deletingLastPathComponent
        guard step.to.deletingLastPathComponent == parent, canRename(in: parent), DeletionGuard.realPath(parent) == parent else {
            throw TextToolError("The folder of this file has changed.")
        }
        // Fails when the new name is taken.
        try FileManager.default.moveItem(atPath: step.from, toPath: step.to)
    }
}

/// Carries out steps in an order in which every new name is free, also when files swap their names.
private struct Run {
    let steps: [RenameStep]
    let move: (RenameStep) throws -> Void
    private(set) var report = RenameReport()
    /// Which step waits for a name to become free.
    private let waiting: [String: Int]
    private var isDone: [Bool]

    init(steps: [RenameStep], move: @escaping (RenameStep) throws -> Void) {
        self.steps = steps
        self.move = move
        waiting = Dictionary(steps.indices.map { (Self.key(steps[$0].to), $0) }) { first, _ in first }
        isDone = steps.map { _ in false }
    }

    private static func key(_ path: String) -> String { RenamePlan.key(path.deletingLastPathComponent, path.lastPathComponent) }

    mutating func start() {
        let sources = Dictionary(steps.indices.map { (Self.key(steps[$0].from), $0) }) { first, _ in first }
        // Folder by folder, because the paths below a folder change with its name.
        var folders: [(name: String, steps: [Int])] = []
        var positions: [String: Int] = [:]
        for index in steps.indices {
            let folder = steps[index].from.deletingLastPathComponent
            if let position = positions[folder] {
                folders[position].steps.append(index)
            } else {
                positions[folder] = folders.count
                folders.append((folder, [index]))
            }
        }
        for folder in folders {
            for index in folder.steps {
                let holder = sources[Self.key(steps[index].to)]
                if holder == nil || holder == index { finish(from: index) }
            }
            // What is left wait for each other in a circle.
            for index in folder.steps where !isDone[index] { swap(startingAt: index) }
        }
    }

    /// Does one step, then the one that waited for the old name, and so on.
    private mutating func finish(from first: Int) {
        var next: Int? = first
        while let index = next, !isDone[index] {
            isDone[index] = true
            attempt(steps[index])
            next = waiting[Self.key(steps[index].from)]
        }
    }

    private mutating func swap(startingAt index: Int) {
        let step = steps[index]
        isDone[index] = true
        let name = step.from.lastPathComponent as NSString
        let fileExtension = name.pathExtension.isEmpty ? "" : "." + name.pathExtension
        let parked = "\(step.from.deletingLastPathComponent)/\(name.deletingPathExtension) \(UUID().uuidString.prefix(8))\(fileExtension)"
        do { try move(RenameStep(from: step.from, to: parked)) } catch {
            report.failures.append(.init(step: step, message: error.localizedDescription))
            return
        }
        if let next = waiting[Self.key(step.from)] { finish(from: next) }
        do {
            try move(RenameStep(from: parked, to: step.to))
            report.completed.append(step)
        } catch {
            report.failures.append(.init(step: step, message: error.localizedDescription))
            // Back to the old name. If that is gone too, the file is reported where it is, so an undo still finds it.
            if (try? move(RenameStep(from: parked, to: step.from))) == nil { report.completed.append(RenameStep(from: step.from, to: parked)) }
        }
    }

    private mutating func attempt(_ step: RenameStep) {
        do {
            try move(step)
            report.completed.append(step)
        } catch {
            report.failures.append(.init(step: step, message: error.localizedDescription))
        }
    }
}

private extension String {
    var withoutTrailingSlash: String { count > 1 && hasSuffix("/") ? String(dropLast()) : self }
}
