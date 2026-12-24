// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import Observation

struct NetworkSpeedPoint: Identifiable {
    let date: Date
    let rate: NetworkRate
    var id: Date { date }
}

/// Measures the network once a second while the tool is on, rarely while the screen sleeps, and never while it is off.
@MainActor
@Observable
final class NetworkSpeedStore {
    private struct DayUsage: Codable {
        var day = Calendar.current.startOfDay(for: .now)
        var received: UInt64 = 0
        var sent: UInt64 = 0
    }

    private static let unitPreference = Preference(key: "network.unit", defaultValue: NetworkUnit.bytes)
    private static let dayPreference = Preference(key: "network.today", defaultValue: DayUsage())
    static let historyLength = 60

    private(set) var rate = NetworkRate()
    /// The last minute.
    private(set) var history: [NetworkSpeedPoint] = []
    private(set) var today = NetworkCounters()
    /// Apps using the network now. Nil until the first result, and only updated while the details are open.
    private(set) var apps: [NetworkAppUsage]?
    var unit: NetworkUnit {
        didSet {
            Self.unitPreference.save(unit)
            onChange()
        }
    }

    /// Called after every reading. The menu bar item is drawn from here, without SwiftUI.
    @ObservationIgnored var onChange: () -> Void = {}

    @ObservationIgnored private let readCounters: () -> [String: NetworkCounters]
    @ObservationIgnored private let clock = ContinuousClock()
    @ObservationIgnored private var meter = NetworkMeter(wrapsAt32Bits: true)
    @ObservationIgnored private var day: DayUsage
    @ObservationIgnored private var nextDay = Date.distantPast
    @ObservationIgnored private var readingsSinceSave = 0
    @ObservationIgnored private var isOn = false
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var appLoop: Task<Void, Never>?
    @ObservationIgnored private var screenObservers: [Task<Void, Never>] = []

    init(readCounters: @escaping () -> [String: NetworkCounters] = NetworkInterfaces.readCounters) {
        self.readCounters = readCounters
        unit = Self.unitPreference.load()
        day = Self.dayPreference.load()
        startNewDayIfNeeded(.now)
        publishDay()
    }

    func setMeasuring(_ isOn: Bool) {
        guard isOn != self.isOn else { return }
        self.isOn = isOn
        if isOn {
            meter = NetworkMeter(wrapsAt32Bits: true)
            observeScreens()
            start(every: .seconds(1))
        } else {
            loop?.cancel()
            loop = nil
            save()
            screenObservers.forEach { $0.cancel() }
            screenObservers = []
            stopWatchingApps()
            rate = NetworkRate()
            history = []
        }
    }

    /// Keeps today's total when the app quits.
    func save() {
        readingsSinceSave = 0
        Self.dayPreference.save(day)
    }

    // MARK: - Measuring

    private func start(every interval: Duration) {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                self?.measure()
                // The tolerance lets macOS combine this with other wakeups, which saves battery.
                try? await Task.sleep(for: interval, tolerance: interval / 10)
            }
        }
    }

    private func measure() {
        guard let reading = meter.update(readCounters(), at: clock.now) else { return onChange() }
        let now = Date.now
        startNewDayIfNeeded(now)
        day.received += reading.moved.received
        day.sent += reading.moved.sent
        publishDay()
        if reading.rate != rate { rate = reading.rate }
        history.append(NetworkSpeedPoint(date: now, rate: rate))
        if history.count > Self.historyLength { history.removeFirst(history.count - Self.historyLength) }

        readingsSinceSave += 1
        if readingsSinceSave >= 60 { save() }
        onChange()
    }

    private func startNewDayIfNeeded(_ now: Date) {
        guard now >= nextDay else { return }
        let start = Calendar.current.startOfDay(for: now)
        nextDay = Calendar.current.date(byAdding: .day, value: 1, to: start) ?? now.addingTimeInterval(86_400)
        if day.day != start { day = DayUsage(day: start) }
    }

    private func publishDay() {
        let total = NetworkCounters(received: day.received, sent: day.sent)
        if total != today { today = total }
    }

    /// Nobody sees the menu bar while the screen sleeps. A reading now and then keeps the total right,
    /// because the counters start over every 4 GB.
    private func observeScreens() {
        let center = NSWorkspace.shared.notificationCenter
        screenObservers = [
            Task { [weak self] in
                for await _ in center.notifications(named: NSWorkspace.screensDidSleepNotification).map({ _ in () }) { self?.start(every: .seconds(10)) }
            },
            Task { [weak self] in
                for await _ in center.notifications(named: NSWorkspace.screensDidWakeNotification).map({ _ in () }) { self?.start(every: .seconds(1)) }
            },
        ]
    }

    // MARK: - Apps

    func watchApps() {
        guard appLoop == nil else { return }
        appLoop = Task { [weak self] in
            let sampler = NetworkAppSampler()
            _ = try? await sampler.sample()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                let apps = try? await sampler.sample()
                guard !Task.isCancelled else { return }
                self?.apps = apps ?? []
            }
        }
    }

    func stopWatchingApps() {
        appLoop?.cancel()
        appLoop = nil
        apps = nil
    }
}
