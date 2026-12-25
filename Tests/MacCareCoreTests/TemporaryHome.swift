// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
@testable import MacCareCore

/// A throwaway home folder, so tests never touch real user data.
final class TemporaryHome {
    let path: String

    init() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "maccare-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        // The temporary directory is itself reached through a symbolic link.
        path = DeletionGuard.realPath(url.path)!
    }

    deinit { try? FileManager.default.removeItem(atPath: path) }

    @discardableResult
    func file(_ relativePath: String, bytes: Int = 1) throws -> String {
        let full = path + "/" + relativePath
        try folder(relativePath.deletingLastPathComponent)
        try Data(repeating: 1, count: bytes).write(to: URL(fileURLWithPath: full))
        return full
    }

    func write(_ relativePath: String, _ text: String) throws {
        try file(relativePath)
        try text.write(toFile: path + "/" + relativePath, atomically: true, encoding: .utf8)
    }

    @discardableResult
    func folder(_ relativePath: String) throws -> String {
        let full = path + "/" + relativePath
        try FileManager.default.createDirectory(atPath: full, withIntermediateDirectories: true)
        return full
    }

    func link(_ relativePath: String, to target: String) throws {
        try FileManager.default.createSymbolicLink(atPath: path + "/" + relativePath, withDestinationPath: target)
    }

    func exists(_ relativePath: String) -> Bool {
        FileManager.default.fileExists(atPath: path + "/" + relativePath)
    }
}
