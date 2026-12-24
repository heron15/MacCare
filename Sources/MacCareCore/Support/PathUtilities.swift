import Foundation

extension String {
    /// True when this path is `directory` or lies inside it. Compares whole components,
    /// so `/a/bc` is not inside `/a/b`.
    func isPath(inside directory: String) -> Bool {
        self == directory || hasPrefix(directory.hasSuffix("/") ? directory : directory + "/")
    }

    var lastPathComponent: String { (self as NSString).lastPathComponent }
    var deletingLastPathComponent: String { (self as NSString).deletingLastPathComponent }
}
