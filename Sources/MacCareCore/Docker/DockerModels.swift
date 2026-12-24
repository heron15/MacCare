// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public enum DockerState: Sendable, Equatable {
    case notInstalled, stopped, running
}

/// One row of `docker system df`.
public struct DockerUsage: Sendable, Equatable, Identifiable {
    public enum Kind: String, Sendable, CaseIterable {
        case images = "Images"
        case containers = "Containers"
        case volumes = "Local Volumes"
        case buildCache = "Build Cache"
    }

    public let kind: Kind
    public let count: Int
    public let size: Int64
    public let reclaimable: Int64

    public var id: Kind { kind }
}

/// Something in Docker that may be removed. There is deliberately no case for containers
/// or volumes: they can hold databases and other data that exists nowhere else.
public enum DockerJunk: Sendable, Hashable, Identifiable {
    case buildCache(size: Int64)
    /// An image no container uses, not even a stopped one.
    case image(reference: String, size: Int64, age: String)

    public var id: String {
        switch self {
        case .buildCache: "build-cache"
        case let .image(reference, _, _): "image:" + reference
        }
    }

    public var size: Int64 {
        switch self {
        case let .buildCache(size), let .image(_, size, _): size
        }
    }
}

public struct DockerReport: Sendable, Equatable {
    public let usage: [DockerUsage]
    public let junk: [DockerJunk]

    public static let empty = DockerReport(usage: [], junk: [])
}

public enum DockerError: LocalizedError, Equatable {
    case notRunning
    case unreadable
    case noLongerUnused
    case refused

    public var errorDescription: String? {
        switch self {
        case .notRunning: "Docker is not running."
        case .unreadable: "Docker did not answer as expected. Check that Docker has finished starting."
        case .noLongerUnused: "Skipped, because it is in use now or no longer exists."
        case .refused: "Docker did not allow this to be removed."
        }
    }
}
