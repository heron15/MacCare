import AppKit

/// Turns bundle IDs into app names. Looking them up is slow, so each one is remembered.
@MainActor
enum AppNames {
    private static var known: [String: String] = [:]

    static func name(of bundleID: String) -> String {
        if let name = known[bundleID] { return name }
        let name = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?.deletingPathExtension().lastPathComponent ?? bundleID
        known[bundleID] = name
        return name
    }
}
