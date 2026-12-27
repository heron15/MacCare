// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Darwin
import Foundation

/// Reads the assets, colors and imports of one Flutter project. Runs nothing from it and changes nothing.
/// Remembers what it learned from each file, so after a change only the changed files are read again.
public actor FlutterCodeReader {
    private struct Entry {
        let path: String
        let size: Int64
        let date: Date
    }

    private struct Known {
        let size: Int64
        let date: Date
        let facts: DartFacts
    }

    /// Larger data files are not lists of assets.
    private static let largestDataFile = 2_000_000
    /// Folders with packages and generated files.
    private static let skipped: Set<String> = ["build", "node_modules", "Pods", "ephemeral"]
    /// Folders with the native part of the app. It can open assets too.
    private static let native = ["android/", "ios/", "macos/", "windows/", "linux/", "web/"]
    private static let nativeExtensions: Set<String> = ["kt", "java", "swift", "m", "mm", "h", "cc", "cpp", "xml", "plist", "gradle", "kts", "html", "js"]

    public nonisolated let project: String
    private var known: [String: Known] = [:]
    /// Of everything that was looked at last time.
    private var lastState: Int?

    public init(project: String) { self.project = project }

    /// Nil when nothing changed since the last time. `force` reads the state again anyway.
    public func read(force: Bool = false) async throws -> FlutterCode? {
        let project = project
        let files = try await inCancellableBackground { try Self.list(project) }
        var hasher = Hasher()
        for file in files { hasher.combine(file.path); hasher.combine(file.size); hasher.combine(file.date) }
        let state = hasher.finalize()
        guard force || state != lastState else { return nil }

        let known = known
        let (code, facts) = try await inCancellableBackground { try Self.analyze(files, in: project, known: known) }
        self.known = facts
        lastState = state
        return code
    }

    // MARK: - Reading

    /// Every file that matters, with paths relative to the project.
    private static func list(_ project: String) throws -> [Entry] {
        guard let cPath = strdup(project) else { return [] }
        defer { free(cPath) }
        var arguments: [UnsafeMutablePointer<CChar>?] = [cPath, nil]
        guard let stream = fts_open(&arguments, FTS_PHYSICAL | FTS_XDEV | FTS_NOCHDIR, nil) else { return [] }
        defer { fts_close(stream) }

        let start = project.utf8.count + 1
        var files: [Entry] = []
        var visited = 0
        while let entry = fts_read(stream) {
            visited += 1
            if visited.isMultiple(of: 1024) { try Task.checkCancellation() }
            let level = entry.pointee.fts_level
            guard level > 0 else { continue }
            let path = String(decoding: String(cString: entry.pointee.fts_path).utf8.dropFirst(start), as: UTF8.self)
            let name = path.lastPathComponent
            switch Int32(entry.pointee.fts_info) {
            case FTS_D:
                if name.hasPrefix(".") || skipped.contains(name) { fts_set(stream, entry, FTS_SKIP) }
            case FTS_F:
                guard !name.hasPrefix("."), !isNative(path) || nativeExtensions.contains((name as NSString).pathExtension), let info = entry.pointee.fts_statp?.pointee else { continue }
                files.append(Entry(path: path, size: Int64(info.st_size), date: Date(timeIntervalSince1970: TimeInterval(info.st_mtimespec.tv_sec) + TimeInterval(info.st_mtimespec.tv_nsec) / 1e9)))
            default:
                continue
            }
        }
        return files.sorted { $0.path < $1.path }
    }

    private static func isNative(_ path: String) -> Bool { native.contains { path.hasPrefix($0) } }

    private static func analyze(_ files: [Entry], in project: String, known: [String: Known]) throws -> (FlutterCode, [String: Known]) {
        func data(_ path: String) -> Data? { try? Data(contentsOf: URL(fileURLWithPath: project + "/" + path)) }

        let dart = files.filter { $0.path.hasSuffix(".dart") }
        var facts: [String: Known] = [:]
        var changed: [Entry] = []
        for file in dart {
            if let old = known[file.path], old.size == file.size, old.date == file.date { facts[file.path] = old } else { changed.append(file) }
        }
        for (file, found) in zip(changed, try readFacts(changed.map { project + "/" + $0.path })) {
            facts[file.path] = Known(size: file.size, date: file.date, facts: found)
        }

        let bundle = PubspecAssets(data("pubspec.yaml").map { String(decoding: $0, as: UTF8.self) } ?? "")
        // `assets` and whatever else the app brings along. Code and settings next to them are not assets.
        let folders = Set(bundle.paths.compactMap { $0.contains("/") ? String($0.prefix { $0 != "/" }) + "/" : nil }).union(["assets/"])
        let assets = files.filter { file in
            (folders.contains { file.path.hasPrefix($0) } && !file.path.hasPrefix("lib/") && !isNative(file.path) && !file.path.hasSuffix(".dart")) || bundle.paths.contains(file.path)
        }

        var mentions: [String: Set<String>] = ["pubspec.yaml": AssetMentions.inYAML(bundle.textOutsideList)]
        for file in files where !file.path.contains("/") && file.path != "pubspec.yaml" && (file.path.hasSuffix(".yaml") || file.path.hasSuffix(".yml")) && !file.path.hasPrefix("pubspec") {
            mentions[file.path] = data(file.path).map { AssetMentions.inYAML(String(decoding: $0, as: UTF8.self)) }
        }
        for file in files where isNative(file.path) && !file.path.hasSuffix(".dart") && file.size < largestDataFile {
            try Task.checkCancellation()
            mentions[file.path] = data(file.path).map { AssetMentions.inCode(String(decoding: $0, as: UTF8.self)) }
        }
        for file in assets where file.path.hasSuffix(".json") && file.size < largestDataFile {
            try Task.checkCancellation()
            mentions[file.path] = data(file.path).map(AssetMentions.inJSON)
        }

        let analyzer = FlutterCodeAnalyzer(
            files: assets.map { .init(path: $0.path, size: $0.size, date: $0.date) }, bundle: bundle,
            dart: facts.mapValues(\.facts), mentions: mentions
        )
        return (analyzer.analyze(), facts)
    }

    /// Large apps have thousands of files, so several are read at the same time.
    private static func readFacts(_ paths: [String]) throws -> [DartFacts] {
        nonisolated(unsafe) let results = UnsafeMutableBufferPointer<DartFacts?>.allocate(capacity: paths.count)
        results.initialize(repeating: nil)
        defer {
            results.deinitialize()
            results.deallocate()
        }
        let isCancelled = Task.isCancelled
        // Every round writes only its own place.
        DispatchQueue.concurrentPerform(iterations: isCancelled ? 0 : paths.count) { index in
            autoreleasepool { results[index] = DartFacts((try? Data(contentsOf: URL(fileURLWithPath: paths[index]))).map([UInt8].init) ?? []) }
        }
        try Task.checkCancellation()
        return results.map { $0 ?? DartFacts([]) }
    }
}
