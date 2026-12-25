// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public enum LogLevel: Int, Sendable, Comparable, CaseIterable {
    case verbose, debug, info, warning, error

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

public struct LogLine: Sendable, Equatable, Identifiable {
    /// Counts up, so a later line always has a higher number.
    public let id: Int
    public let text: String
    public let level: LogLevel
}

/// The running log of a device. Lines are collected here until the reader takes them,
/// so a device that writes thousands of lines a second does not keep the app busy.
public final class DeviceLog: @unchecked Sendable {
    /// Lines that wait to be taken. Older ones make room.
    private static let waitingLines = 5000

    private let lock = NSLock()
    private var waiting: [LogLine] = []
    private var ending: String?
    private var hasEnded = false
    private var nextID = 0
    private var task: Task<Void, Never>?

    /// `start` runs in the background and returns the tool to read from, or throws why there is nothing to read.
    init(level: @escaping @Sendable (String) -> LogLevel, start: @escaping @Sendable () throws -> (executable: String, arguments: [String])) {
        task = Task.detached(priority: .utility) { [weak self] in
            do {
                let (executable, arguments) = try start()
                for await event in CommandStream.run(executable, arguments) {
                    switch event {
                    case let .line(text): self?.add(text, level: level(text))
                    case .ended: self?.end("The log ended. Is the device still on?")
                    }
                }
            } catch {
                self?.end(error.localizedDescription)
            }
        }
    }

    deinit { task?.cancel() }

    /// Everything that arrived since the last call. `ended` says why the log stopped, once it has.
    public func take() -> (lines: [LogLine], ended: String?) {
        lock.withLock {
            defer { waiting.removeAll(keepingCapacity: true) }
            return (waiting, hasEnded ? ending : nil)
        }
    }

    /// Ends the tool that reads the log.
    public func stop() { task?.cancel() }

    private func add(_ text: String, level: LogLevel) {
        lock.withLock {
            waiting.append(LogLine(id: nextID, text: text, level: level))
            nextID += 1
            if waiting.count > Self.waitingLines { waiting.removeFirst(waiting.count - Self.waitingLines) }
        }
    }

    private func end(_ reason: String) {
        lock.withLock {
            ending = reason
            hasEnded = true
        }
    }
}

enum LogParser {
    /// `12-26 14:03:11.123  1234  5678 E Tag: text`, the format `adb logcat -v threadtime` writes.
    static func androidLevel(_ line: String) -> LogLevel {
        guard let match = line.prefixMatch(of: /\d\d-\d\d \d\d:\d\d:\d\d\.\d+\s+\d+\s+\d+\s([A-Z])\s/) else { return .info }
        return switch match.output.1 {
        case "V": .verbose
        case "D": .debug
        case "W": .warning
        case "E", "F", "A": .error
        default: .info
        }
    }

    /// `2026-12-26 14:03:11.123 E  Runner[12:34] text`, the compact format of Apple's `log stream`.
    static func appleLevel(_ line: String) -> LogLevel {
        guard let match = line.prefixMatch(of: /\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d+\s+([A-Za-z]{1,2})\s/) else { return .info }
        return switch match.output.1 {
        case "Db": .debug
        case "E", "F": .error
        default: .info
        }
    }
}
