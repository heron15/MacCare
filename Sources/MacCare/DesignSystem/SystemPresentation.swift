// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore

/// Turns raw readings into words and a status. Shared by the overview and the menu bar.
extension ThermalLevel {
    var title: String {
        switch self {
        case .normal: "Normal"
        case .warm: "Warm"
        case .hot: "Hot"
        case .critical: "Very hot"
        }
    }

    var note: String {
        switch self {
        case .normal: "Running cool"
        case .warm: "Slightly warm"
        case .hot: "macOS is slowing down"
        case .critical: "Needs to cool down"
        }
    }

    var status: Status {
        switch self {
        case .normal: .good
        case .warm: .warning
        case .hot: .serious
        case .critical: .critical
        }
    }

    var symbol: String {
        switch self {
        case .normal: "thermometer.low"
        case .warm: "thermometer.medium"
        case .hot, .critical: "thermometer.high"
        }
    }
}

extension SystemSnapshot {
    var cpuStatus: Status { cpuUsage > 0.85 ? .serious : cpuUsage > 0.6 ? .warning : .good }

    var cpuNote: String {
        switch cpuStatus {
        case .good: "Plenty of room"
        case .warning: "Busy"
        case .serious, .critical: "Very busy"
        }
    }
}

extension MemoryUsage {
    var status: Status {
        switch pressure {
        case .normal: .good
        case .warning: .warning
        case .critical: .critical
        }
    }

    var note: String {
        switch pressure {
        case .normal: "Enough memory"
        case .warning: "Getting tight"
        case .critical: "Too much open"
        }
    }
}

extension DiskUsage {
    var status: Status { fraction > 0.95 ? .critical : fraction > 0.88 ? .serious : fraction > 0.8 ? .warning : .good }
}

extension BatteryStatus {
    var status: Status { isPluggedIn || fraction > 0.2 ? .good : fraction > 0.1 ? .warning : .serious }

    var note: String {
        if isCharging { return "Charging" }
        if isPluggedIn { return "Plugged in" }
        return status == .good ? "On battery" : "Charge soon"
    }

    var symbol: String { isCharging ? "battery.100percent.bolt" : "battery.75percent" }
}

/// The most important thing to know about the Mac right now.
struct SystemSummary {
    let status: Status
    let title: String
    let message: String
    var destination: AppDestination?
}

extension SystemSnapshot {
    /// The worst reading decides. Of equally bad ones, the first in this list.
    var summary: SystemSummary {
        let problems = [
            SystemSummary(
                status: memory.status, title: "Memory is running low",
                message: "Quit something you do not need. This slows down everything else.", destination: .section(.processes)
            ),
            SystemSummary(
                status: thermal.status, title: "Your Mac is \(thermal.title.lowercased())",
                message: "Look for something that keeps the CPU busy.", destination: .section(.processes)
            ),
            SystemSummary(
                status: disk.status, title: "Storage is filling up",
                message: "\(Format.disk(disk.available)) left. Clean caches and old build files.", destination: .cleaner(.storage)
            ),
            SystemSummary(
                status: cpuStatus, title: "Your Mac is busy", message: "See what is using the CPU.", destination: .section(.processes)
            ),
            SystemSummary(
                status: battery?.status ?? .good, title: "The battery is low", message: "Connect the charger soon."
            ),
        ].filter { $0.status > .good }

        guard let worst = problems.max(by: { $0.status < $1.status }) else {
            return SystemSummary(status: .good, title: "Your Mac is running well", message: "Nothing needs your attention.")
        }
        return problems.first { $0.status == worst.status } ?? worst
    }
}
