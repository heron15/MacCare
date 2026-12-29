// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Darwin

/// A port one of the user's programs is listening on.
public struct ListeningPort: Sendable, Equatable, Identifiable {
    public let port: Int
    public let pid: pid_t
    public let programName: String
    public let tool: DeveloperTool?
    public let projectPath: String?
    /// Other devices in the network cannot connect.
    public let isLocalOnly: Bool
    public let protection: ProcessProtection

    public var id: String { "\(port)-\(pid)" }
    public var projectName: String? { projectPath?.lastPathComponent }

    /// A server the user probably started, not a port an app or build tool took for itself.
    /// macOS hands out the ports from 49152 up at random.
    public var isLocalServer: Bool { projectPath != nil && tool != .gradle && port < 49152 && !protection.isProtected }
}

/// Finds open ports of the current user's programs. Other users' programs cannot be read without administrator rights.
public struct PortScanner: Sendable {
    public init() {}

    public func scan() async -> [ListeningPort] {
        (try? await inBackground { Self.read() }) ?? []
    }

    static func read(policy: ProcessProtectionPolicy = .live) -> [ListeningPort] {
        ProcessTable.readStartTimes().keys.flatMap { pid -> [ListeningPort] in
            let sockets = Dictionary(grouping: ProcessInspector.listeningSockets(of: pid), by: \.port)
            guard !sockets.isEmpty, let path = ProcessInspector.executablePath(of: pid) else { return [] }
            let tool = DeveloperTool.identify(path: path, arguments: ProcessInspector.arguments(of: pid))
            let project = ProcessInspector.workingDirectory(of: pid).flatMap { $0 == "/" ? nil : $0 }
            let isApp = ProcessGrouper.owningApplication(of: path) != nil
            return sockets.map { port, sockets in
                ListeningPort(
                    port: port, pid: pid, programName: path.lastPathComponent, tool: tool, projectPath: isApp ? nil : project,
                    isLocalOnly: sockets.allSatisfy(\.isLocalOnly),
                    protection: policy.evaluate(pid: pid, userID: policy.currentUserID, path: path)
                )
            }
        }
        .sorted { ($0.port, $0.pid) < ($1.port, $1.pid) }
    }
}
