// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public enum CommandError: LocalizedError {
    case failed(command: String, status: Int32)

    public var errorDescription: String? {
        switch self {
        case let .failed(command, status): "\(command) failed with exit code \(status)."
        }
    }
}

/// Runs a system tool by absolute path. Arguments are passed directly, never through a shell.
enum CommandRunner {
    static func run(_ executable: String, _ arguments: [String], input: Data? = nil, timeout: TimeInterval = 60) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(["LC_ALL": "C"]) { $1 }

        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let inputPipe = input.map { _ in Pipe() }
        process.standardInput = inputPipe ?? FileHandle.nullDevice
        try process.run()
        if let input, let inputPipe { send(input, to: inputPipe.fileHandleForWriting) }

        // A tool that hangs must not block the app forever.
        let watchdog = DispatchWorkItem { [process] in process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
        defer { watchdog.cancel() }

        // Drain the pipe before waiting, otherwise a full pipe buffer deadlocks the child.
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            throw CommandError.failed(command: executable, status: process.terminationStatus)
        }
        return String(decoding: data, as: UTF8.self)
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
