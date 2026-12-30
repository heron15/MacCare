// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// What a tool that keeps running reports.
public enum CommandEvent: Sendable, Equatable {
    case line(String)
    /// The tool ended by itself. Not sent when the listener stopped it.
    case ended(status: Int32)
}

/// Runs a tool that keeps writing, such as a log or a tunnel, and hands over its lines.
/// The tool is stopped when nobody reads the stream any more, and when the app quits.
enum CommandStream {
    /// Lines that wait for a slow reader. Older ones are dropped, so the memory stays small.
    private static let waitingLines = 4000

    /// `endsWithApp` also stops the tool when the app crashes. Use it where a leftover would do harm.
    /// `input` is what the tool reads. It cannot be used together with `endsWithApp`.
    static func run(
        _ executable: String, _ arguments: [String], environment: [String: String] = [:], folder: String? = nil, input: Pipe? = nil,
        endsWithApp: Bool = false
    ) -> AsyncStream<CommandEvent> {
        AsyncStream(bufferingPolicy: .bufferingNewest(waitingLines)) { continuation in
            let process = Process()
            var variables = ProcessInfo.processInfo.environment.merging(["LC_ALL": "C"]) { $1 }.merging(environment) { $1 }
            if endsWithApp {
                process.executableURL = URL(fileURLWithPath: "/bin/sh")
                process.arguments = ["-c", guardScript, "sh", executable] + arguments
                variables["MACCARE_PID"] = String(ProcessInfo.processInfo.processIdentifier)
            } else {
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
            }
            process.environment = variables
            if let folder { process.currentDirectoryURL = URL(fileURLWithPath: folder) }

            let pipe = Pipe()
            let reader = pipe.fileHandleForReading
            process.standardOutput = pipe
            process.standardError = pipe
            process.standardInput = input ?? FileHandle.nullDevice

            let lines = LineSplitter()
            reader.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty else {
                    handle.readabilityHandler = nil
                    return
                }
                for line in lines.add(data) { continuation.yield(.line(line)) }
            }
            process.terminationHandler = { process in
                ChildProcesses.shared.remove(process)
                let status = process.terminationStatus
                // The last lines may still be on their way.
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) {
                    reader.readabilityHandler = nil
                    if let rest = lines.rest() { continuation.yield(.line(rest)) }
                    continuation.yield(.ended(status: status))
                    continuation.finish()
                }
            }

            // Registered first, because a tool that fails at once ends before `run` returns.
            let child = ChildProcesses.shared.add(process)
            continuation.onTermination = { _ in ChildProcesses.shared.stop(child) }
            do {
                try process.run()
            } catch {
                ChildProcesses.shared.remove(process)
                reader.readabilityHandler = nil
                continuation.yield(.line(error.localizedDescription))
                continuation.yield(.ended(status: -1))
                continuation.finish()
            }
        }
    }

    /// Starts the tool given as arguments and ends it when the shell is asked to stop, or when the app is gone.
    /// The text is fixed. What changes is passed as arguments, so nothing is read as shell code.
    private static let guardScript = #"""
    "$@" &
    child=$!
    trap 'kill "$child" 2>/dev/null' TERM INT HUP
    ( while kill -0 "$MACCARE_PID" 2>/dev/null; do sleep 2; done; kill "$child" 2>/dev/null ) >/dev/null 2>&1 &
    watch=$!
    wait "$child"
    status=$?
    kill "$watch" 2>/dev/null
    exit "$status"
    """#
}

/// Tools started by `CommandStream` that still run. None of them may outlive the app.
public final class ChildProcesses: @unchecked Sendable {
    public static let shared = ChildProcesses()

    private let lock = NSLock()
    private var running: [ObjectIdentifier: Process] = [:]

    func add(_ process: Process) -> ObjectIdentifier {
        let id = ObjectIdentifier(process)
        lock.withLock { running[id] = process }
        return id
    }

    func remove(_ process: Process) {
        lock.withLock { running[ObjectIdentifier(process)] = nil }
    }

    func stop(_ id: ObjectIdentifier) {
        guard let process = lock.withLock({ running.removeValue(forKey: id) }), process.isRunning else { return }
        process.terminate()
    }

    /// Called when the app quits.
    public func stopAll() {
        let processes = lock.withLock {
            defer { running = [:] }
            return Array(running.values)
        }
        for process in processes where process.isRunning { process.terminate() }
    }
}

/// Cuts the bytes a tool writes into lines. A line can arrive in several pieces.
final class LineSplitter: @unchecked Sendable {
    /// A tool that never ends its line must not fill the memory.
    private static let longestLine = 64_000

    private let lock = NSLock()
    private var pending = Data()

    func add(_ data: Data) -> [String] {
        lock.withLock {
            pending.append(data)
            var lines: [String] = []
            while let end = pending.firstIndex(of: 0x0A) {
                lines.append(Self.text(pending[pending.startIndex..<end]))
                pending.removeSubrange(pending.startIndex...end)
            }
            if pending.count > Self.longestLine {
                lines.append(Self.text(pending))
                pending.removeAll()
            }
            return lines
        }
    }

    /// What came after the last line break.
    func rest() -> String? {
        lock.withLock {
            defer { pending.removeAll() }
            return pending.isEmpty ? nil : Self.text(pending)
        }
    }

    private static func text(_ data: Data) -> String {
        var text = String(decoding: data, as: UTF8.self)
        if text.hasSuffix("\r") { text.removeLast() }
        return text
    }
}
