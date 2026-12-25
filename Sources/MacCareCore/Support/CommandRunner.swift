// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public enum CommandError: LocalizedError {
    /// `message` is what the tool itself said, if anything.
    case failed(command: String, status: Int32, message: String = "")

    public var errorDescription: String? {
        switch self {
        case let .failed(command, status, message):
            message.isEmpty ? "\(command.lastPathComponent) failed with exit code \(status)." : message
        }
    }
}

/// Runs a system tool by absolute path. Arguments are passed directly, never through a shell.
enum CommandRunner {
    static func run(
        _ executable: String, _ arguments: [String], input: Data? = nil, environment: [String: String] = [:], timeout: TimeInterval = 60
    ) throws -> String {
        String(decoding: try data(executable, arguments, input: input, environment: environment, timeout: timeout), as: UTF8.self)
    }

    /// Same as `run`, for tools that answer with a file such as a picture.
    static func data(
        _ executable: String, _ arguments: [String], input: Data? = nil, environment: [String: String] = [:], timeout: TimeInterval = 60
    ) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(["LC_ALL": "C"]) { $1 }.merging(environment) { $1 }

        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        let inputPipe = input.map { _ in Pipe() }
        process.standardInput = inputPipe ?? FileHandle.nullDevice
        try process.run()
        if let input, let inputPipe { send(input, to: inputPipe.fileHandleForWriting) }

        // A tool that hangs must not block the app forever.
        let watchdog = DispatchWorkItem { [process] in process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
        defer { watchdog.cancel() }

        // Drain both pipes before waiting, otherwise a full pipe buffer deadlocks the child.
        let message = ErrorText(reading: errors.fileHandleForReading)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            throw CommandError.failed(command: executable, status: process.terminationStatus, message: message.lastLine())
        }
        return data
    }

    /// Writes in the background, because the tool may already answer while it still reads.
    private static func send(_ input: Data, to handle: FileHandle) {
        // Without this, a tool that quits early would take the app down with it.
        _ = fcntl(handle.fileDescriptor, F_SETNOSIGPIPE, 1)
        DispatchQueue.global(qos: .userInitiated).async {
            try? handle.write(contentsOf: input)
            try? handle.close()
        }
    }
}

/// Collects what a tool writes to its error output while it runs.
private final class ErrorText: @unchecked Sendable {
    private let finished = DispatchSemaphore(value: 0)
    private var data = Data()

    init(reading handle: FileHandle) {
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            data = handle.readDataToEndOfFile()
            finished.signal()
        }
    }

    /// Does not wait long, because a background program started by the tool can keep the pipe open.
    func lastLine() -> String {
        guard finished.wait(timeout: .now() + 1) == .success else { return "" }
        let lines = String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline)
        return lines.last.map { String($0.trimmingCharacters(in: .whitespaces).prefix(300)) } ?? ""
    }
}

/// Moves slow, blocking work off the caller's thread.
public func inBackground<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
    try await Task.detached(priority: .userInitiated, operation: work).value
}

/// Same, but stops when the calling task is cancelled. The work must check for that itself.
func inCancellableBackground<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
    let task = Task.detached(priority: .userInitiated, operation: work)
    return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
}
