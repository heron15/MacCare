// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Darwin
import Foundation
import IOKit

/// Reads machine-wide metrics from the kernel. An actor because CPU usage is the
/// difference between two consecutive readings.
public actor SystemSampler {
    private let host = mach_host_self()
    private let pageSize = Int64(getpagesize())
    private var previousTicks: CPUTicks?

    public init() {}

    public func sample() -> SystemSnapshot {
        SystemSnapshot(
            date: .now,
            cpuUsage: readCPUUsage(),
            memory: readMemory(),
            disk: Self.readDisk(),
            battery: Self.readBattery(),
            thermal: ThermalLevel(ProcessInfo.processInfo.thermalState),
            uptime: ProcessInfo.processInfo.systemUptime
        )
    }

    // MARK: - CPU

    private func readCPUUsage() -> Double {
        var info = host_cpu_load_info()
        let status = withHostInfo(&info) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, $1) }
        guard status == KERN_SUCCESS else { return 0 }

        let ticks = CPUTicks(
            user: info.cpu_ticks.0, system: info.cpu_ticks.1,
            idle: info.cpu_ticks.2, nice: info.cpu_ticks.3
        )
        defer { previousTicks = ticks }
        return previousTicks.map { ticks.usage(since: $0) } ?? 0
    }

    // MARK: - Memory

    private func readMemory() -> MemoryUsage {
        var info = vm_statistics64()
        let status = withHostInfo(&info) { host_statistics64(host, HOST_VM_INFO64, $0, $1) }
        let total = Int64(ProcessInfo.processInfo.physicalMemory)

        var used: Int64 = 0
        var compressed: Int64 = 0
        if status == KERN_SUCCESS {
            // Same definition as Activity Monitor: app + wired + compressed.
            let app = Int64(info.internal_page_count) - Int64(info.purgeable_count)
            compressed = Int64(info.compressor_page_count) * pageSize
            used = (app + Int64(info.wire_count)) * pageSize + compressed
        }

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        let hasSwap = sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0

        return MemoryUsage(
            total: total,
            used: min(max(used, 0), total),
            compressed: compressed,
            swapUsed: hasSwap ? Int64(swap.xsu_used) : 0,
            pressure: Self.readMemoryPressure()
        )
    }

    private static func readMemoryPressure() -> MemoryUsage.Pressure {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else {
            return .normal
        }
        return switch level {
        case 4: .critical
        case 2: .warning
        default: .normal
        }
    }

    private func withHostInfo<T>(
        _ value: inout T,
        _ body: (host_info_t, UnsafeMutablePointer<mach_msg_type_number_t>) -> kern_return_t
    ) -> kern_return_t {
        let capacity = MemoryLayout<T>.size / MemoryLayout<integer_t>.size
        var count = mach_msg_type_number_t(capacity)
        return withUnsafeMutablePointer(to: &value) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: capacity) { body($0, &count) }
        }
    }

    // MARK: - Disk

    private static func readDisk() -> DiskUsage {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        let values = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: keys)
        return DiskUsage(
            total: Int64(values?.volumeTotalCapacity ?? 0),
            available: values?.volumeAvailableCapacityForImportantUsage ?? 0
        )
    }

    // MARK: - Battery

    private static func readBattery() -> BatteryStatus? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        func value<T>(_ key: String) -> T? {
            IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? T
        }
        guard let current: Int = value("CurrentCapacity"),
              let maximum: Int = value("MaxCapacity"), maximum > 0 else { return nil }

        let centiCelsius: Int? = value("Temperature")
        return BatteryStatus(
            fraction: min(1, Double(current) / Double(maximum)),
            isCharging: value("IsCharging") ?? false,
            isPluggedIn: value("ExternalConnected") ?? false,
            cycleCount: value("CycleCount"),
            temperatureCelsius: centiCelsius.map { Double($0) / 100 }
        )
    }
}

struct CPUTicks: Equatable {
    let user, system, idle, nice: UInt32

    /// Busy share between two readings. The kernel counters are 32-bit and wrap around.
    func usage(since previous: CPUTicks) -> Double {
        let busy = Double(user &- previous.user) + Double(system &- previous.system) + Double(nice &- previous.nice)
        let total = busy + Double(idle &- previous.idle)
        return total > 0 ? busy / total : 0
    }
}
