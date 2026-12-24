// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import Foundation

public enum TerminationMode: Sendable {
    /// Asks the process to close, giving it a chance to save.
    case quit
    /// Stops it immediately. Unsaved work is lost.
    case force
}

public enum TerminationResult: Sendable, Equatable {
    case stopped
    case stillRunning
}

public enum TerminationError: LocalizedError, Equatable {
    case protected(String)
    case forceNotAllowed
    case notPermitted(String)
    case refused(String)

    public var errorDescription: String? {
        switch self {
        case let .protected(reason): reason
        case .forceNotAllowed: "This can only be stopped normally, because forcing it could damage data."
        case let .notPermitted(name): "macOS did not allow \(name) to be stopped."
        case let .refused(name): "\(name) did not accept the request to quit."
        }
    }
}

public struct ProcessTerminator: Sendable {
    let policy: ProcessProtectionPolicy
    var startTime: @Sendable (pid_t) -> Int64? = { ProcessTable.readStartTime(of: $0) }
    /// Returns 0 or an errno value.
    var sendSignal: @Sendable (pid_t, Int32) -> Int32 = { kill($0, $1) == 0 ? 0 : errno }
    /// Long enough for programs whose memory was swapped to disk, such as idle Gradle daemons.
    var gracePeriod: Duration = .seconds(15)

    init(policy: ProcessProtectionPolicy) {
        self.policy = policy
    }

    public init() {
        self.init(policy: .live)
    }

    public func terminate(_ group: ProcessGroup, mode: TerminationMode) async throws -> TerminationResult {
        if let reason = group.protection.reason { throw TerminationError.protected(reason) }
        if mode == .force, !group.canForceQuit { throw TerminationError.forceNotAllowed }

        var awaited = group.members
        switch (group.origin, mode) {
        case (.simulator, _):
            _ = try CommandRunner.run("/usr/bin/xcrun", ["simctl", "shutdown", "all"])
            return .stopped
        case (.application, .quit):
            try quitApplication(group)
            awaited = [group.root]
        case (_, .quit):
            // A database's main process shuts its own workers down cleanly.
            try signal(group.tool?.isDatabase == true ? [group.root] : group.members, SIGTERM)
        case (_, .force):
            try signal(group.members, SIGKILL)
        }
        return await waitForExit(of: awaited)
    }

    private func quitApplication(_ group: ProcessGroup) throws {
        guard isSameProcess(group.root) else { return }
        guard let app = NSRunningApplication(processIdentifier: group.root.pid) else {
            return try signal([group.root], SIGTERM)
        }
        guard app.terminate() else { throw TerminationError.refused(group.name) }
    }

    private func signal(_ records: [ProcessRecord], _ signal: Int32) throws {
        var denied: String?
        for record in records {
            // The list may be seconds old. Never signal a PID that now belongs to something else.
            guard isSameProcess(record),
                  !policy.evaluate(pid: record.pid, userID: record.userID, path: record.path).isProtected
            else { continue }
            let error = sendSignal(record.pid, signal)
            if error != 0, error != ESRCH { denied = record.name }
        }
        if let denied { throw TerminationError.notPermitted(denied) }
    }

    private func isSameProcess(_ record: ProcessRecord) -> Bool {
        startTime(record.pid) == record.identity.startTime
    }

    private func waitForExit(of records: [ProcessRecord]) async -> TerminationResult {
        let clock = ContinuousClock()
        let deadline = clock.now + gracePeriod
        while clock.now < deadline {
            if !records.contains(where: isSameProcess) { return .stopped }
            do { try await Task.sleep(for: .milliseconds(150)) } catch { break }
        }
        return records.contains(where: isSameProcess) ? .stillRunning : .stopped
    }
}
