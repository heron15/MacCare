// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Darwin
import Foundation

/// One line of `ps` output.
struct ProcessStatusRow: Equatable {
    let pid: pid_t
    let parentPID: pid_t
    let userID: uid_t
    let cpuSeconds: Double
    let cpuPercent: Double
    let residentBytes: Int64
    let command: String

    init?(line: Substring) {
        let fields = line.split(separator: " ", maxSplits: 6, omittingEmptySubsequences: true)
        guard fields.count == 7,
              let pid = pid_t(fields[0]),
              let parentPID = pid_t(fields[1]),
              let userID = uid_t(fields[2]),
              let cpuSeconds = Self.seconds(from: fields[3]),
              let cpuPercent = Double(fields[4]),
              let residentKB = Int64(fields[5]) else { return nil }
        self.pid = pid
        self.parentPID = parentPID
        self.userID = userID
        self.cpuSeconds = cpuSeconds
        self.cpuPercent = cpuPercent
        self.residentBytes = residentKB * 1024
        self.command = fields[6].trimmingCharacters(in: .whitespaces)
    }

    /// Parses `[[days-]hours:]minutes:seconds`.
    static func seconds(from text: Substring) -> Double? {
        let dayParts = text.split(separator: "-")
        guard let clock = dayParts.last, dayParts.count <= 2 else { return nil }
        var days = 0.0
        if dayParts.count == 2 {
            guard let value = Double(dayParts[0]) else { return nil }
            days = value
        }
        var total = 0.0
        for part in clock.split(separator: ":") {
            guard let value = Double(part) else { return nil }
            total = total * 60 + value
        }
        return days * 86_400 + total
    }
}

/// Lists every process. `ps` is used for CPU and memory because it can read processes
/// of all users, which lets the app show system processes without administrator rights.
enum ProcessTable {
    static func readStatus() throws -> [ProcessStatusRow] {
        try CommandRunner
            .run("/bin/ps", ["-axww", "-o", "pid=,ppid=,uid=,time=,pcpu=,rss=,comm="])
            .split(separator: "\n")
            .compactMap(ProcessStatusRow.init)
    }

    /// Start time of every live process in microseconds. Zombies are left out.
    static func readStartTimes() -> [pid_t: Int64] {
        var mib = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0 else { return [:] }

        let stride = MemoryLayout<kinfo_proc>.stride
        // Leave room for processes that start between the two calls.
        var list = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 64)
        size = list.count * stride
        guard sysctl(&mib, 3, &list, &size, nil, 0) == 0 else { return [:] }

        return list.prefix(size / stride).reduce(into: [:]) { result, info in
            guard Int32(info.kp_proc.p_stat) != SZOMB else { return }
            result[info.kp_proc.p_pid] = startTime(of: info)
        }
    }

    static func readStartTime(of pid: pid_t) -> Int64? {
        var mib = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0,
              Int32(info.kp_proc.p_stat) != SZOMB else { return nil }
        return startTime(of: info)
    }

    private static func startTime(of info: kinfo_proc) -> Int64 {
        let time = info.kp_proc.p_un.__p_starttime
        return Int64(time.tv_sec) * 1_000_000 + Int64(time.tv_usec)
    }
}
