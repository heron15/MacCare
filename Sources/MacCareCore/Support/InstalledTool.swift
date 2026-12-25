// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Finds command line tools the user installed. An app opened from Finder does not know the Terminal's search path,
/// so the usual folders are looked through instead.
public enum InstalledTool {
    static let folders = ["/opt/homebrew/bin", "/usr/local/bin"]

    public static func path(of name: String, alsoIn extraFolders: [String] = []) -> String? {
        (folders + extraFolders).map { $0 + "/" + name }.first(where: FileManager.default.isExecutableFile)
    }

    /// A search path for tools that start other tools, such as `scrcpy`, which needs `adb`.
    static var searchPath: String {
        (folders + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]).joined(separator: ":")
    }
}
