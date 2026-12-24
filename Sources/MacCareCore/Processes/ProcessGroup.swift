// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public enum ProcessKind: String, Sendable, CaseIterable, Identifiable {
    case app, developer, background, system

    public var id: Self { self }
}

/// Processes that belong together, shown as one row. For example, a browser and all its
/// helpers, or `npm run dev` and the servers it started.
public struct ProcessGroup: Sendable, Equatable, Identifiable {
    public enum Origin: Sendable, Equatable {
        case application(bundlePath: String)
        case simulator
        case plain
    }

    public let id: String
    public let name: String
    public let kind: ProcessKind
    public let origin: Origin
    public let tool: DeveloperTool?
    public let explanation: String
    public let protection: ProcessProtection
    /// The process that started the others.
    public let root: ProcessRecord
    public let members: [ProcessRecord]
    public let ports: [Int]
    public let projectPath: String?

    public let cpuPercent: Double
    public let memory: Int64

    public var projectName: String? { projectPath?.lastPathComponent }
    public var canForceQuit: Bool { !protection.isProtected && tool?.isDatabase != true && origin != .simulator }

    public var bundlePath: String? {
        if case let .application(path) = origin { path } else { nil }
    }
}
