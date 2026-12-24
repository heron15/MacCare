// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

enum Format {
    static func disk(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file)) }
    static func memory(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .memory)) }
    static func percent(_ fraction: Double) -> String { fraction.formatted(.percent.precision(.fractionLength(0))) }

    /// Percent of one core, as in Activity Monitor.
    static func cpu(_ percent: Double) -> String {
        (percent / 100).formatted(.percent.precision(.fractionLength(percent < 10 ? 1 : 0)))
    }

    static func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.days, .hours, .minutes], width: .abbreviated, maximumUnitCount: 2))
    }

    /// `4:05`, or `1:04:05` from one hour on.
    static func clock(_ seconds: TimeInterval) -> String {
        Duration.seconds(Int(seconds)).formatted(.time(pattern: seconds < 3600 ? .minuteSecond : .hourMinuteSecond))
    }

    static func homeRelative(_ path: String) -> String { (path as NSString).abbreviatingWithTildeInPath }
}
