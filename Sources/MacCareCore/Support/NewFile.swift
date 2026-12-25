// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Creates files and folders without ever replacing something that exists.
enum NewFile {
    static func write(_ data: Data, name: String, fileExtension: String, in folder: URL) throws -> URL {
        try create { number in
            let url = folder.appending(path: name + suffix(number) + "." + fileExtension)
            try data.write(to: url, options: .withoutOverwriting)
            return url
        }
    }

    static func move(_ file: URL, name: String, fileExtension: String, in folder: URL) throws -> URL {
        try create { number in
            let url = folder.appending(path: name + suffix(number) + "." + fileExtension)
            try FileManager.default.moveItem(at: file, to: url)
            return url
        }
    }

    /// For a file or folder whose full name is known, with or without an extension.
    static func move(_ file: URL, named fileName: String, in folder: URL) throws -> URL {
        let fileExtension = (fileName as NSString).pathExtension
        let name = (fileName as NSString).deletingPathExtension
        return try create { number in
            let url = folder.appending(path: name + suffix(number) + (fileExtension.isEmpty ? "" : "." + fileExtension))
            try FileManager.default.moveItem(at: file, to: url)
            return url
        }
    }

    static func folder(_ name: String, in parent: URL) throws -> URL {
        try create { number in
            let url = parent.appending(path: name + suffix(number), directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
            return url
        }
    }

    /// Creates a folder and fills it. Removes it again when that fails or is cancelled.
    static func folder(_ name: String, in parent: URL, fill: (URL) throws -> Void) throws -> URL {
        let url = try folder(name, in: parent)
        do { try fill(url) } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
        return url
    }

    private static func suffix(_ number: Int) -> String { number == 1 ? "" : " \(number)" }

    private static func create(_ attempt: (Int) throws -> URL) throws -> URL {
        for number in 1...1000 {
            do { return try attempt(number) } catch CocoaError.fileWriteFileExists { continue }
        }
        throw TextToolError("There are too many files with this name.")
    }
}
