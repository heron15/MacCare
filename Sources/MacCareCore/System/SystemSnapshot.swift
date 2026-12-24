// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public struct SystemSnapshot: Sendable, Equatable {
    public let date: Date
    /// Share of all cores in use, 0...1.
    public let cpuUsage: Double
    public let memory: MemoryUsage
    public let disk: DiskUsage
    public let battery: BatteryStatus?
    public let thermal: ThermalLevel
    public let uptime: TimeInterval
}

public struct MemoryUsage: Sendable, Equatable {
    public enum Pressure: Sendable { case normal, warning, critical }

    public let total: Int64
    public let used: Int64
    public let compressed: Int64
    public let swapUsed: Int64
    public let pressure: Pressure

    public var fraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

public struct DiskUsage: Sendable, Equatable {
    public let total: Int64
    /// Space macOS can make available, including purgeable files. Matches Finder.
    public let available: Int64

    public var used: Int64 { max(0, total - available) }
    public var fraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

public struct BatteryStatus: Sendable, Equatable {
    public let fraction: Double
    public let isCharging: Bool
    public let isPluggedIn: Bool
    public let cycleCount: Int?
    public let temperatureCelsius: Double?
}

public enum ThermalLevel: Int, Sendable, Comparable {
    case normal, warm, hot, critical

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    init(_ state: ProcessInfo.ThermalState) {
        switch state {
        case .nominal: self = .normal
        case .fair: self = .warm
        case .serious: self = .hot
        case .critical: self = .critical
        @unknown default: self = .normal
        }
    }
}
