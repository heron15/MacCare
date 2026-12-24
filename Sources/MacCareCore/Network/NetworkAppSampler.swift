// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Network use of one app, including its helper processes.
public struct NetworkAppUsage: Sendable, Equatable, Identifiable {
    /// Path of the app or program, or its name if the path is unknown.
    public let id: String
    public let name: String
    public let rate: NetworkRate
}

/// Finds out which apps use the network. Runs `nettop`, so it is only used while someone is looking.
public actor NetworkAppSampler {
    struct Row: Equatable {
        let pid: pid_t
        let name: String
        let counters: NetworkCounters
    }

    private var meter = NetworkMeter()
    private let clock = ContinuousClock()

    public init() {}

    /// Busiest apps since the previous call. The first call returns nothing.
    public func sample() throws -> [NetworkAppUsage] {
        let output = try CommandRunner.run(
            "/usr/bin/nettop", ["-P", "-L", "1", "-x", "-n", "-t", "external", "-J", "bytes_in,bytes_out"], timeout: 5
        )
        var counters: [String: NetworkCounters] = [:]
        var names: [String: String] = [:]
        for row in Self.parse(output) {
            let path = ProcessInspector.executablePath(of: row.pid)
            let id = path.flatMap(ProcessGrouper.applicationBundle) ?? path ?? row.name
            // Counted per process, so an app does not lose traffic when one of its helpers ends.
            let key = "\(row.pid) \(id)"
            counters[key] = row.counters
            names[key] = id
        }
        guard let readings = meter.updateEach(counters, at: clock.now) else { return [] }

        var rates: [String: NetworkRate] = [:]
        for (key, rate) in readings {
            guard let id = names[key] else { continue }
            rates[id, default: NetworkRate()].download += rate.download
            rates[id, default: NetworkRate()].upload += rate.upload
        }
        return rates
            .filter { $0.value.download + $0.value.upload > 0 }
            .map { NetworkAppUsage(id: $0.key, name: Self.displayName($0.key), rate: $0.value) }
            .sorted { ($0.rate.download + $0.rate.upload, $1.name) > ($1.rate.download + $1.rate.upload, $0.name) }
    }

    /// Lines look like `Google Chrome H.31229,4147222,311423,`. The name may contain commas and dots.
    static func parse(_ output: String) -> [Row] {
        output.split(separator: "\n").compactMap { line in
            var fields = line.split(separator: ",", omittingEmptySubsequences: false)
            if fields.last?.isEmpty == true { fields.removeLast() }
            guard fields.count >= 3, let sent = UInt64(fields.removeLast()), let received = UInt64(fields.removeLast()) else { return nil }
            let process = fields.joined(separator: ",")
            guard let dot = process.lastIndex(of: "."), let pid = pid_t(process[process.index(after: dot)...]) else { return nil }
            return Row(pid: pid, name: String(process[..<dot]), counters: NetworkCounters(received: received, sent: sent))
        }
    }

    private static func displayName(_ id: String) -> String {
        let name = id.lastPathComponent
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }
}
