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
