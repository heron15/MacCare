// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// A file or folder in the shared storage of an Android device.
public struct DeviceFile: Sendable, Equatable, Identifiable {
    public let name: String
    public let isFolder: Bool
    public let size: Int64

    public var id: String { name }
}

/// The part of an Android device that every app and the user share: Download, DCIM, Pictures and so on.
public enum DeviceStorage {
    public static let root = "/sdcard"

    /// Keeps a path inside the shared storage, whatever it contains.
    static func isInside(_ path: String) -> Bool {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        return path.isPath(inside: root) && !parts.contains("..") && !parts.contains(".") && !path.contains("\0") && !path.contains("\n")
    }

    /// The folder above, or nil at the top.
    public static func parent(of path: String) -> String? {
        path == root || !isInside(path) ? nil : path.deletingLastPathComponent
    }

    public static func path(of name: String, in folder: String) -> String { folder + "/" + name }

    /// Reads `ls -lA`. Folders first, then by name as Finder sorts.
    static func parse(_ output: String) -> [DeviceFile] {
        output.split(whereSeparator: \.isNewline).compactMap { line -> DeviceFile? in
            guard let match = line.wholeMatch(of: /([dl-])\S*\s+\d+\s+\S+\s+\S+\s+(\d+)\s+\d{4}-\d\d-\d\d\s+\d\d:\d\d\s(.+)/) else { return nil }
            var name = String(match.output.3)
            let isLink = match.output.1 == "l"
            if isLink, let arrow = name.firstRange(of: " -> ") { name = String(name[..<arrow.lowerBound]) }
            guard name != ".", name != "..", !name.contains("/") else { return nil }
            return DeviceFile(name: name, isFolder: match.output.1 != "-", size: Int64(match.output.2) ?? 0)
        }
        .sorted { ($0.isFolder ? 0 : 1, $0.name.lowercased()) < ($1.isFolder ? 0 : 1, $1.name.lowercased()) }
    }
}
