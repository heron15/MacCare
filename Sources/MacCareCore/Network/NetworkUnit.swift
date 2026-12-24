// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public enum NetworkUnit: String, Sendable, Codable, CaseIterable, Identifiable {
    /// KB/s and MB/s, as downloads show it.
    case bytes
    /// Kbps and Mbps, as internet providers advertise it. Eight times the number.
    case bits

    public var id: Self { self }

    /// Short text of about the same length at every speed, such as `0 KB/s`, `4.2 MB/s` or `118 MB/s`.
    public func text(_ bytesPerSecond: Double) -> String {
        let units = self == .bytes ? ["KB/s", "MB/s", "GB/s"] : ["Kbps", "Mbps", "Gbps"]
        var value = max(0, bytesPerSecond) * (self == .bytes ? 1 : 8) / 1000
        var index = 0
        // 999.5 would be written as 1000.
        while value >= 999.5, index < units.count - 1 {
            value /= 1000
            index += 1
        }
        let digits = value < 0.05 || value >= 99.95 || (index == 0 && value >= 9.95) ? 0 : 1
        return String(format: "%.\(digits)f ", locale: Locale(identifier: "en_US_POSIX"), value) + units[index]
    }
}
