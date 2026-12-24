// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Reports a group once when it stays above a CPU limit for long enough.
/// Short spikes, such as opening an app, are ignored.
public struct HighUsageDetector: Sendable {
    private var busySince: [String: Date] = [:]
    private var lastAlert: [String: Date] = [:]
    private let cooldown: TimeInterval

    public init(cooldown: TimeInterval = 30 * 60) {
        self.cooldown = cooldown
    }

    public mutating func update(
        _ groups: [ProcessGroup], threshold: Double, duration: TimeInterval, now: Date = .now
    ) -> [ProcessGroup] {
        let busy = groups.filter { $0.cpuPercent >= threshold }
        let busyIDs = Set(busy.map(\.id))
        busySince = busySince.filter { busyIDs.contains($0.key) }
        lastAlert = lastAlert.filter { now.timeIntervalSince($0.value) < cooldown }

        return busy.filter { group in
            let start = busySince[group.id, default: now]
            busySince[group.id] = start
            guard now.timeIntervalSince(start) >= duration, lastAlert[group.id] == nil else { return false }
            lastAlert[group.id] = now
            return true
        }
    }
}
