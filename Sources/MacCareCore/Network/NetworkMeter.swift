// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Bytes a network port has moved since it came up.
public struct NetworkCounters: Sendable, Equatable {
    public var received: UInt64
    public var sent: UInt64

    public init(received: UInt64 = 0, sent: UInt64 = 0) {
        self.received = received
        self.sent = sent
    }
}

/// Bytes per second.
public struct NetworkRate: Sendable, Equatable {
    public var download: Double
    public var upload: Double

    public init(download: Double = 0, upload: Double = 0) {
        self.download = download
        self.upload = upload
    }
}

/// Turns counters into speed. Pure, so it is easy to test.
public struct NetworkMeter: Sendable {
    public struct Reading: Sendable, Equatable {
        /// Bytes moved since the previous reading.
        public let moved: NetworkCounters
        public let rate: NetworkRate
    }

    private var previous: (counters: [String: NetworkCounters], time: ContinuousClock.Instant)?

    private let wrapsAt32Bits: Bool

    /// macOS gives apps only the lower 32 bits of a port's counters, so they start over every 4 GB.
    public init(wrapsAt32Bits: Bool = false) { self.wrapsAt32Bits = wrapsAt32Bits }

    /// Speed of all sources together. Returns nil for the first reading, which has nothing to compare with.
    public mutating func update(_ counters: [String: NetworkCounters], at time: ContinuousClock.Instant) -> Reading? {
        guard let (moved, seconds) = advance(to: counters, at: time) else { return nil }
        let total = moved.values.reduce(into: NetworkCounters()) {
            $0.received += $1.received
            $0.sent += $1.sent
        }
        return Reading(moved: total, rate: total.rate(over: seconds))
    }

    /// Speed of every source on its own.
    mutating func updateEach(_ counters: [String: NetworkCounters], at time: ContinuousClock.Instant) -> [String: NetworkRate]? {
        advance(to: counters, at: time).map { moved, seconds in moved.mapValues { $0.rate(over: seconds) } }
    }

    private mutating func advance(
        to counters: [String: NetworkCounters], at time: ContinuousClock.Instant
    ) -> (moved: [String: NetworkCounters], seconds: Double)? {
        guard let previous else {
            self.previous = (counters, time)
            return nil
        }
        // Dividing by the measured time, not the planned one, keeps the speed right when a reading is late.
        let seconds = (time - previous.time) / .seconds(1)
        guard seconds > 0 else { return nil }
        self.previous = (counters, time)

        var moved: [String: NetworkCounters] = [:]
        for (name, current) in counters {
            // A source that just appeared may carry old traffic, so it only counts from the next reading on.
            guard let old = previous.counters[name] else { continue }
            moved[name] = NetworkCounters(received: distance(old.received, current.received), sent: distance(old.sent, current.sent))
        }
        return (moved, seconds)
    }

    private func distance(_ old: UInt64, _ new: UInt64) -> UInt64 {
        if new >= old { return new - old }
        // Going down means the counter either started over at 4 GB, which gives a small step, or was reset.
        guard wrapsAt32Bits, old < 1 << 32 else { return 0 }
        let step = new + (1 << 32) - old
        return step < 1 << 31 ? step : 0
    }
}

private extension NetworkCounters {
    func rate(over seconds: Double) -> NetworkRate {
        NetworkRate(download: Double(received) / seconds, upload: Double(sent) / seconds)
    }
}
