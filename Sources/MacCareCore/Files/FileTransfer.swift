// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public enum TransferMode: String, Sendable, CaseIterable, Codable {
    case move, copy
}

/// Moves or copies files into a folder. Never overwrites: a taken name gets a number.
public enum FileTransfer {
    public struct Result: Sendable {
        public var completed: [URL] = []
        public var failures: [(source: URL, message: String)] = []
    }

    public static func transfer(_ sources: [URL], to folder: URL, mode: TransferMode) async -> Result {
        await Task.detached(priority: .userInitiated) {
            var result = Result()
            for source in sources {
                do {
                    if mode == .move, isSameFolder(source.deletingLastPathComponent(), folder) {
                        result.completed.append(source)
                        continue
                    }
                    let target = availableURL(for: source.lastPathComponent, in: folder)
                    switch mode {
                    case .move: try FileManager.default.moveItem(at: source, to: target)
                    case .copy: try FileManager.default.copyItem(at: source, to: target)
                    }
                    result.completed.append(source)
                } catch {
                    result.failures.append((source, error.localizedDescription))
                }
            }
            return result
        }.value
    }

    /// `name.txt`, then `name 2.txt`, `name 3.txt` and so on.
    public static func availableURL(for name: String, in folder: URL) -> URL {
        let base = (name as NSString).deletingPathExtension
        let fileExtension = (name as NSString).pathExtension
        var url = folder.appendingPathComponent(name)
        var number = 2
        while (try? FileManager.default.attributesOfItem(atPath: url.path)) != nil {
            let numbered = "\(base) \(number)" + (fileExtension.isEmpty ? "" : ".\(fileExtension)")
            url = folder.appendingPathComponent(numbered)
            number += 1
        }
        return url
    }

    private static func isSameFolder(_ lhs: URL, _ rhs: URL) -> Bool {
        lhs.resolvingSymlinksInPath().standardizedFileURL.path == rhs.resolvingSymlinksInPath().standardizedFileURL.path
    }
}

/// Names and folders for screenshots and recordings.
public enum CaptureFile {
    public static func url(prefix: String, fileExtension: String, in folder: URL, date: Date = .now) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return FileTransfer.availableURL(for: "\(prefix) \(formatter.string(from: date)).\(fileExtension)", in: folder)
    }
}
