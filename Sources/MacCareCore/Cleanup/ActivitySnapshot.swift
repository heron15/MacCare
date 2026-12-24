// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import Foundation

/// What is running right now, used to avoid deleting files that are in use.
struct ActivitySnapshot: Sendable {
    var bundleIDs: Set<String> = []
    var tools: Set<DeveloperTool> = []
    var workingDirectories: [String] = []

    /// Shared cache folders that hold data for more than one app of a vendor.
    private static let vendorApps: [String: [String]] = [
        "Google": ["com.google.Chrome", "com.google.android.studio"],
        "BraveSoftware": ["com.brave.Browser"],
        "Firefox": ["org.mozilla.firefox"],
        "Mozilla": ["org.mozilla.firefox"],
        "Microsoft Edge": ["com.microsoft.edgemac"],
        "JetBrains": ["com.jetbrains."],
        "Arc": ["company.thebrowser.Browser"],
    ]

    static func current() -> ActivitySnapshot {
        var snapshot = ActivitySnapshot()
        snapshot.bundleIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))

        let currentUser = getuid()
        for row in (try? ProcessTable.readStatus()) ?? [] where row.userID == currentUser {
            let path = ProcessInspector.executablePath(of: row.pid) ?? row.command
            guard let tool = DeveloperTool.identify(path: path, arguments: ProcessInspector.arguments(of: row.pid))
            else { continue }
            snapshot.tools.insert(tool)
            if let directory = ProcessInspector.workingDirectory(of: row.pid) {
                snapshot.workingDirectories.append(directory)
            }
        }
        return snapshot
    }

    func blockedReason(for path: String, rule: CleanupRule) -> String? {
        if let tool = rule.blockingTools.intersection(tools).min() {
            return "Stop \(tool.displayName) first"
        }
        if isRunning(anyOf: rule.blockingApps) { return "Close its app first" }

        switch rule.source {
        case .contents:
            let name = path.lastPathComponent
            return isRunning(anyOf: Self.vendorApps[name] ?? []) || bundleIDs.contains(name) ? "Close its app first" : nil
        case .projectArtifacts:
            let project = path.deletingLastPathComponent
            return workingDirectories.contains { $0.isPath(inside: project) } ? "Project is running" : nil
        case .folders:
            return nil
        }
    }

    private func isRunning(anyOf prefixes: [String]) -> Bool {
        prefixes.contains { prefix in bundleIDs.contains { $0.hasPrefix(prefix) } }
    }
}
