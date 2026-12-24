// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// A PID alone is reused by macOS. PID plus start time identifies one process for good.
public struct ProcessIdentity: Sendable, Hashable {
    public let pid: pid_t
    public let startTime: Int64
}

public struct ProcessRecord: Sendable, Equatable, Identifiable {
    public let identity: ProcessIdentity
    public let parentPID: pid_t
    public let userID: uid_t
    public let path: String
    /// Percent of one core, so 200 means two full cores. Same scale as Activity Monitor.
    public var cpuPercent: Double
    public var memory: Int64

    public var id: ProcessIdentity { identity }
    public var pid: pid_t { identity.pid }
    public var name: String { path.lastPathComponent }
}
