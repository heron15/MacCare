// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Produces the grouped process list. Keeps the previous reading to calculate live CPU use,
/// and caches facts that never change during a process's life.
public actor ProcessMonitor {
    private struct CPUReading {
        let seconds: Double
        let time: ContinuousClock.Instant
    }

    private let policy: ProcessProtectionPolicy
    private let grouper: ProcessGrouper
    private let clock = ContinuousClock()
    private var readings: [ProcessIdentity: CPUReading] = [:]
    private var tools: [ProcessIdentity: DeveloperTool?] = [:]

    public init() {
        policy = .live
        grouper = ProcessGrouper(policy: .live, homeDirectory: NSHomeDirectory())
    }

    public func sample() throws -> [ProcessGroup] {
        let records = try readRecords()
        return grouper.group(records, details: collectDetails(for: records))
    }

    private func readRecords() throws -> [ProcessRecord] {
        let rows = try ProcessTable.readStatus()
        let now = clock.now
        let startTimes = ProcessTable.readStartTimes()
        var newReadings: [ProcessIdentity: CPUReading] = [:]

        let records = rows.compactMap { row -> ProcessRecord? in
            guard let startTime = startTimes[row.pid] else { return nil }
            let identity = ProcessIdentity(pid: row.pid, startTime: startTime)
            let reading = CPUReading(seconds: row.cpuSeconds, time: now)
            newReadings[identity] = reading
            let isOwn = row.userID == policy.currentUserID

            return ProcessRecord(
                identity: identity,
                parentPID: row.parentPID,
                userID: row.userID,
                path: ProcessInspector.executablePath(of: row.pid) ?? row.command,
                cpuPercent: cpuPercent(from: readings[identity], to: reading) ?? row.cpuPercent,
                memory: (isOwn ? ProcessInspector.memoryFootprint(of: row.pid) : nil) ?? row.residentBytes
            )
        }
        readings = newReadings
        return records
    }

    private func cpuPercent(from previous: CPUReading?, to current: CPUReading) -> Double? {
        guard let previous else { return nil }
        let elapsed = (current.time - previous.time) / .seconds(1)
        guard elapsed > 0.2 else { return nil }
        return max(0, (current.seconds - previous.seconds) / elapsed * 100)
    }

    private func collectDetails(for records: [ProcessRecord]) -> [ProcessIdentity: ProcessDetails] {
        var details: [ProcessIdentity: ProcessDetails] = [:]
        var currentTools: [ProcessIdentity: DeveloperTool?] = [:]

        for record in records
        where record.userID == policy.currentUserID && !ProcessProtectionPolicy.isSystemPath(record.path) {
            let tool = tool(for: record)
            currentTools[record.identity] = .some(tool)

            // Ports and folders are only interesting for command-line programs. Skipping apps
            // avoids walking hundreds of open files per browser process.
            guard tool != nil || ProcessGrouper.applicationBundle(in: record.path) == nil else { continue }
            details[record.identity] = ProcessDetails(
                tool: tool,
                workingDirectory: ProcessInspector.workingDirectory(of: record.pid),
                ports: ProcessInspector.listeningPorts(of: record.pid)
            )
        }
        tools = currentTools
        return details
    }

    private func tool(for record: ProcessRecord) -> DeveloperTool? {
        // Node servers rename themselves shortly after launch, so a plain match is checked again.
        if let cached = tools[record.identity], cached != .node { return cached }
        return DeveloperTool.identify(path: record.path, arguments: ProcessInspector.arguments(of: record.pid))
    }
}
