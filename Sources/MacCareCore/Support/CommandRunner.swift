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
    static func run(_ executable: String, _ arguments: [String], timeout: TimeInterval = 60) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(["LC_ALL": "C"]) { $1 }

        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        try process.run()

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
}
