// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Extra facts about a process that are only collected when they are useful.
struct ProcessDetails: Sendable, Equatable {
    var tool: DeveloperTool?
    var workingDirectory: String?
    var ports: Set<Int> = []
}

/// Turns the flat process list into rows a person can understand. Pure, so it is easy to test.
struct ProcessGrouper: Sendable {
    let policy: ProcessProtectionPolicy
    let homeDirectory: String

    func group(_ records: [ProcessRecord], details: [ProcessIdentity: ProcessDetails]) -> [ProcessGroup] {
        let byPID = Dictionary(records.map { ($0.pid, $0) }, uniquingKeysWith: { first, _ in first })
        let buckets = Dictionary(grouping: records) { bucket(for: $0, byPID: byPID, details: details) }
        return buckets.map { makeGroup($0, members: $1, details: details) }
    }

    // MARK: - Assigning processes to groups

    private enum Bucket: Hashable {
        case simulator
        case application(String)
        case developer(ProcessIdentity)
        /// Gradle keeps one idle daemon per version. They are listed and stopped together.
        case gradle
        case system(path: String)
        case single(ProcessIdentity)

        var id: String {
            switch self {
            case .simulator: "simulator"
            case .gradle: "gradle"
            case let .application(path): "app:\(path)"
            case let .system(path): "system:\(path)"
            case let .developer(identity), let .single(identity): "pid:\(identity.pid):\(identity.startTime)"
            }
        }
    }

    private func bucket(
        for record: ProcessRecord,
        byPID: [pid_t: ProcessRecord],
        details: [ProcessIdentity: ProcessDetails]
    ) -> Bucket {
        if record.path.contains("/CoreSimulator/") { return .simulator }
        if isDeveloperProcess(record, details: details) {
            let root = developerRoot(of: record, byPID: byPID, details: details).identity
            return details[root]?.tool == .gradle ? .gradle : .developer(root)
        }
        if ProcessProtectionPolicy.isSystemPath(record.path) { return .system(path: record.path) }
        if let bundle = Self.applicationBundle(in: record.path) { return .application(bundle) }
        return record.userID == policy.currentUserID ? .single(record.identity) : .system(path: record.path)
    }

    private func isDeveloperProcess(_ record: ProcessRecord, details: [ProcessIdentity: ProcessDetails]) -> Bool {
        guard record.userID == policy.currentUserID, let tool = details[record.identity]?.tool else { return false }
        guard let bundle = Self.applicationBundle(in: record.path) else { return true }
        // Gradle runs on Android Studio's Java. Any other tool inside an app belongs to that app.
        return Self.isStandalonePython(record.path, bundle: bundle) || tool == .gradle
    }

    /// Follows parents while they are developer processes too, so a server joins the command that started it.
    private func developerRoot(
        of record: ProcessRecord,
        byPID: [pid_t: ProcessRecord],
        details: [ProcessIdentity: ProcessDetails]
    ) -> ProcessRecord {
        var root = record
        var visited: Set<pid_t> = [record.pid]
        while let parent = byPID[root.parentPID],
              visited.insert(parent.pid).inserted,
              isDeveloperProcess(parent, details: details) {
            root = parent
        }
        return root
    }

    /// Python ships inside its own Python.app. The one from Apple's developer tools also sits inside Xcode,
    /// but a server that runs on it has nothing to do with Xcode.
    private static func isStandalonePython(_ path: String, bundle: String) -> Bool {
        bundle.lastPathComponent == "Python.app"
            || path.hasPrefix(bundle + "/Contents/Developer/Library/Frameworks/Python3.framework/")
    }

    /// The app a program belongs to. Nil for programs that only happen to be stored inside a bundle.
    static func owningApplication(of path: String) -> String? {
        applicationBundle(in: path).flatMap { isStandalonePython(path, bundle: $0) ? nil : $0 }
    }

    /// The outermost bundle, so helper apps inside a browser count as the browser.
    static func applicationBundle(in path: String) -> String? {
        guard let range = path.range(of: ".app/") else { return nil }
        return String(path[..<range.upperBound].dropLast())
    }

    // MARK: - Building a group

    private func makeGroup(
        _ bucket: Bucket,
        members: [ProcessRecord],
        details: [ProcessIdentity: ProcessDetails]
    ) -> ProcessGroup {
        let root = findRoot(of: members)
        let memberDetails = members.compactMap { details[$0.identity] }
        let tool: DeveloperTool? = switch bucket {
        case .gradle: .gradle
        // A Gradle child, such as one started by an editor's Java support, does not name the group.
        case .developer: memberDetails.compactMap(\.tool).filter { $0 != .gradle }.min()
        case .simulator, .application, .system, .single: nil
        }
        // Gradle's ports and folders are internal and would only be noise.
        let showsProject = bucket != .gradle
        let description = describe(bucket, root: root, tool: tool)

        return ProcessGroup(
            id: bucket.id,
            name: description.name,
            kind: description.kind,
            origin: description.origin,
            tool: tool,
            explanation: description.explanation,
            protection: policy.evaluate(pid: root.pid, userID: root.userID, path: root.path),
            root: root,
            members: members.sorted { $0.cpuPercent > $1.cpuPercent },
            ports: showsProject ? memberDetails.reduce(into: Set<Int>()) { $0.formUnion($1.ports) }.sorted() : [],
            projectPath: showsProject ? projectPath(details[root.identity]?.workingDirectory) : nil,
            cpuPercent: members.reduce(0) { $0 + $1.cpuPercent },
            memory: members.reduce(0) { $0 + $1.memory }
        )
    }

    /// The member whose parent is outside the group. The oldest wins if there are several.
    private func findRoot(of members: [ProcessRecord]) -> ProcessRecord {
        let pids = Set(members.map(\.pid))
        let candidates = members.filter { !pids.contains($0.parentPID) }
        return (candidates.isEmpty ? members : candidates).min { lhs, rhs in
            (lhs.identity.startTime, lhs.pid) < (rhs.identity.startTime, rhs.pid)
        }!
    }

    private func describe(
        _ bucket: Bucket, root: ProcessRecord, tool: DeveloperTool?
    ) -> (name: String, kind: ProcessKind, origin: ProcessGroup.Origin, explanation: String) {
        switch bucket {
        case .simulator:
            ("iOS Simulator", .developer, .simulator, "Running simulated devices. Stopping shuts all of them down.")
        case let .application(path):
            (
                String(path.lastPathComponent.dropLast(4)), .app, .application(bundlePath: path),
                "An app and its helper processes. Quit asks the app to close normally, so it can save your work."
            )
        case .developer, .gradle:
            (tool?.displayName ?? root.name, .developer, .plain, tool?.explanation ?? "")
        case .system:
            (
                root.name, .system, .plain,
                ProcessProtectionPolicy.isSystemPath(root.path)
                    ? SystemProcessCatalog.explanation(for: root.name)
                    : "A service installed by another app, running with system rights."
            )
        case .single:
            (root.name, .background, .plain, "A program running in the background. Check its location if you do not recognise it.")
        }
    }

    private func projectPath(_ directory: String?) -> String? {
        guard let directory, directory != homeDirectory, directory.isPath(inside: homeDirectory) else { return nil }
        return directory
    }
}
