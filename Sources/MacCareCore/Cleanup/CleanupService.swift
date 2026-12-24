// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public enum ScanEvent: Sendable {
    case found(CleanupItem)
    /// The folder exists but macOS denied access, usually for lack of Full Disk Access.
    case accessDenied(CleanupRule.ID)
}

public struct CleanupReport: Sendable, Equatable {
    public struct Failure: Sendable, Equatable, Identifiable {
        public let path: String
        public let message: String
        public var id: String { path }
    }

    public internal(set) var removedPaths: Set<String> = []
    public internal(set) var freedBytes: Int64 = 0
    public internal(set) var trashedBytes: Int64 = 0
    public internal(set) var failures: [Failure] = []
}

/// Finds and removes cleanable data. Scanning never changes anything on disk.
public struct CleanupService: Sendable {
    let homeDirectory: String
    let rules: [CleanupRule]
    var activity: @Sendable () -> ActivitySnapshot = { .current() }
    var moveToTrash: @Sendable (URL) throws -> Void = {
        try FileManager.default.trashItem(at: $0, resultingItemURL: nil)
    }

    private static let minimumSize: Int64 = 1_000_000
    private static let parallelScans = 4

    init(homeDirectory: String, rules: [CleanupRule]) {
        self.homeDirectory = homeDirectory
        self.rules = rules
    }

    public init() {
        self.init(homeDirectory: NSHomeDirectory(), rules: CleanupCatalog.rules)
    }

    // MARK: - Scanning

    /// Reports items as soon as they are measured. Cancelling the consuming task stops the scan.
    public func scan(projectRoots: [String]) -> AsyncStream<ScanEvent> {
        AsyncStream { continuation in
            let task = Task.detached(priority: .utility) {
                await scan(projectRoots: projectRoots) { continuation.yield($0) }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func scan(projectRoots: [String], report: @escaping @Sendable (ScanEvent) -> Void) async {
        let activity = activity()
        var candidates: [(rule: CleanupRule, path: String)] = []
        for rule in rules {
            do {
                candidates += try locate(rule, projectRoots: projectRoots).map { (rule, $0) }
            } catch is CancellationError {
                return
            } catch {
                report(.accessDenied(rule.id))
            }
        }

        await withTaskGroup(of: Void.self) { group in
            for (index, candidate) in candidates.enumerated() {
                if index >= Self.parallelScans { await group.next() }
                if Task.isCancelled { return }
                group.addTask {
                    if let item = makeItem(candidate.path, rule: candidate.rule, activity: activity) {
                        report(.found(item))
                    }
                }
            }
        }
    }

    private func locate(_ rule: CleanupRule, projectRoots: [String]) throws -> [String] {
        switch rule.source {
        case let .folders(folders):
            return folders.map { homeDirectory + "/" + $0 }.filter(FileManager.default.fileExists)
        case let .contents(folder, exclusions):
            let base = homeDirectory + "/" + folder
            guard FileManager.default.fileExists(atPath: base) else { return [] }
            return try FileManager.default.contentsOfDirectory(atPath: base)
                .filter { $0 != ".DS_Store" && !exclusions.contains($0) }
                .map { base + "/" + $0 }
        case let .projectArtifacts(artifacts):
            return try ProjectArtifactFinder(roots: projectRoots).find(artifacts)
        }
    }

    private func makeItem(_ path: String, rule: CleanupRule, activity: ActivitySnapshot) -> CleanupItem? {
        guard let size = try? DirectorySizer.size(of: path), size >= Self.minimumSize else { return nil }
        let modified = try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date
        return CleanupItem(
            ruleID: rule.id,
            path: path,
            title: title(for: path, rule: rule),
            size: size,
            lastModified: modified,
            blockedReason: activity.blockedReason(for: path, rule: rule)
        )
    }

    private func title(for path: String, rule: CleanupRule) -> String {
        switch rule.source {
        case .contents: path.lastPathComponent
        case .folders: "~" + path.dropFirst(homeDirectory.count)
        case .projectArtifacts: path.deletingLastPathComponent.lastPathComponent + "/" + path.lastPathComponent
        }
    }

    // MARK: - Removing

    /// Removes items one by one. A failure is recorded and does not stop the rest.
    public func remove(
        _ items: [CleanupItem],
        projectRoots: [String],
        progress: @escaping @Sendable (_ completed: Int) -> Void = { _ in }
    ) async -> CleanupReport {
        await Task.detached(priority: .userInitiated) {
            let deletionGuard = DeletionGuard(homeDirectory: homeDirectory, projectRoots: projectRoots)
            var report = CleanupReport()
            for (index, item) in items.enumerated() {
                do {
                    guard let rule = rules.first(where: { $0.id == item.ruleID }) else { throw DeletionError.notCovered }
                    try remove(item, rule: rule, deletionGuard: deletionGuard)
                    report.removedPaths.insert(item.path)
                    switch rule.removal {
                    case .permanent: report.freedBytes += item.size
                    case .trash: report.trashedBytes += item.size
                    }
                } catch {
                    report.failures.append(.init(path: item.path, message: error.localizedDescription))
                }
                progress(index + 1)
            }
            return report
        }.value
    }

    private func remove(_ item: CleanupItem, rule: CleanupRule, deletionGuard: DeletionGuard) throws {
        // Checked again per item, since an app may have been opened since the scan.
        if let reason = activity().blockedReason(for: item.path, rule: rule) { throw DeletionError.inUse(reason) }
        try deletionGuard.validate(item.path, rule: rule)

        switch rule.removal {
        case .trash:
            try moveToTrash(item.url)
        case .permanent:
            if rule.hasReadOnlyFolders { try makeFoldersWritable(in: item.path) }
            try FileManager.default.removeItem(at: item.url)
        }
    }

    private func makeFoldersWritable(in path: String) throws {
        let manager = FileManager.default
        try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        // The enumerator does not follow symbolic links, so nothing outside `path` is touched.
        guard let enumerator = manager.enumerator(atPath: path) else { return }
        while let relativePath = enumerator.nextObject() as? String {
            guard enumerator.fileAttributes?[.type] as? FileAttributeType == .typeDirectory else { continue }
            try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path + "/" + relativePath)
        }
    }
}
