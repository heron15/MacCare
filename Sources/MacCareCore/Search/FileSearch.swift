// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreServices
import Foundation

/// An app that can be opened.
public struct LaunchableApp: Sendable, Equatable, Identifiable {
    public let name: String
    public let path: String

    public var id: String { path }
}

/// Finds apps and files by name. Files come from the index macOS keeps for Spotlight, so nothing is scanned here.
public struct FileSearch: Sendable {
    /// More are asked for than shown, because some are left out afterwards.
    private static let gathered = 80
    /// Spotlight is asked on a queue of its own, one question at a time. Waiting for it never holds up other work.
    private static let queue = DispatchQueue(label: "local.maccare.file-search", qos: .userInitiated)

    let homeDirectory: String
    let applicationFolders: [String]

    public init(
        homeDirectory: String = NSHomeDirectory(),
        applicationFolders: [String] = [
            "/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
            NSHomeDirectory() + "/Applications", "/System/Library/CoreServices/Applications",
        ]
    ) {
        self.homeDirectory = homeDirectory
        self.applicationFolders = applicationFolders
    }

    // MARK: - Apps

    public func apps() async -> [LaunchableApp] {
        (try? await inBackground { listApps() }) ?? []
    }

    /// Only the folders are listed. No app is opened or read.
    func listApps() -> [LaunchableApp] {
        var seen: Set<String> = []
        return applicationFolders.flatMap { folder in
            ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).filter { $0.hasSuffix(".app") }.map { file in
                LaunchableApp(name: String(file.dropLast(4)), path: folder + "/" + file)
            }
        }
        .filter { seen.insert($0.name).inserted }
    }

    // MARK: - Files

    /// Files and folders in the home folder whose name contains `text`, most recently used first.
    public func files(named text: String, limit: Int = 8) async -> [String] {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard text.count >= 3 else { return [] }
        let stopped = Flag()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                // A question that nobody waits for any more is not asked.
                Self.queue.async { continuation.resume(returning: stopped.isSet ? [] : find(text, limit: limit)) }
            }
        } onCancel: {
            stopped.set()
        }
    }

    private final class Flag: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false

        var isSet: Bool { lock.withLock { value } }
        func set() { lock.withLock { value = true } }
    }

    func find(_ text: String, limit: Int) -> [String] {
        guard let query = MDQueryCreate(kCFAllocatorDefault, Self.query(for: text) as CFString, nil, nil) else { return [] }
        MDQuerySetMaxCount(query, Self.gathered)
        MDQuerySetSearchScope(query, [homeDirectory] as CFArray, 0)
        guard MDQueryExecute(query, CFOptionFlags(kMDQuerySynchronous.rawValue)) else { return [] }
        defer { MDQueryStop(query) }

        var found: [(path: String, used: Date)] = []
        for index in 0..<MDQueryGetResultCount(query) {
            guard let pointer = MDQueryGetResultAtIndex(query, index) else { continue }
            let item = Unmanaged<MDItem>.fromOpaque(pointer).takeUnretainedValue()
            guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String, isWorthShowing(path) else { continue }
            let used = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date ?? MDItemCopyAttribute(item, kMDItemContentModificationDate) as? Date
            found.append((path, used ?? .distantPast))
        }
        return found.sorted { $0.used > $1.used }.prefix(limit).map(\.path)
    }

    /// The text is matched as it is. Characters that mean something in a Spotlight query are escaped.
    static func query(for text: String) -> String {
        var escaped = ""
        for character in text {
            if "\\\"'*".contains(character) { escaped.append("\\") }
            escaped.append(character)
        }
        return "kMDItemDisplayName == \"*\(escaped)*\"cd"
    }

    /// Settings, caches and the inside of packages are not what someone looks for by name.
    func isWorthShowing(_ path: String) -> Bool {
        guard path.hasPrefix(homeDirectory + "/") else { return false }
        let parts = path.dropFirst(homeDirectory.count + 1).split(separator: "/")
        if parts.first == "Library" { return false }
        return !parts.contains { $0.hasPrefix(".") || $0 == "node_modules" || $0 == "Pods" || $0 == "build" || $0 == "DerivedData" }
    }
}
