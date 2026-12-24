import Foundation
import MacCareCore
import Observation

struct UsagePoint: Identifiable, Equatable {
    let date: Date
    let cpu: Double
    let memory: Double

    var id: Date { date }
}

/// Live system and process data. Samples slowly in the background and faster while
/// something is on screen, so the app itself stays light.
@MainActor
@Observable
final class MonitorStore {
    private static let historyLength: TimeInterval = 5 * 60

    private(set) var snapshot: SystemSnapshot?
    private(set) var history: [UsagePoint] = []
    private(set) var groups: [ProcessGroup] = []
    private(set) var errorMessage: String?

    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let onHighUsage: (ProcessGroup) -> Void
    @ObservationIgnored private let systemSampler = SystemSampler()
    @ObservationIgnored private let processMonitor = ProcessMonitor()
    @ObservationIgnored private var detector = HighUsageDetector()
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var viewers = 0

    init(settings: SettingsStore, onHighUsage: @escaping (ProcessGroup) -> Void) {
        self.settings = settings
        self.onHighUsage = onHighUsage
    }

    func topGroups(_ count: Int) -> [ProcessGroup] {
        Array(groups.sorted { $0.cpuPercent > $1.cpuPercent }.prefix(count))
    }

    func start() {
        loop?.cancel()
        let interval: Duration = viewers > 0 ? .seconds(3) : .seconds(10)
        loop = Task { [weak self] in
            await self?.refresh()
            // CPU use needs two readings, so the second one follows quickly.
            try? await Task.sleep(for: .seconds(1))
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: interval)
            }
        }
    }

    func viewerAppeared() {
        viewers += 1
        if viewers == 1 { start() }
    }

    func viewerDisappeared() {
        viewers = max(0, viewers - 1)
        if viewers == 0 { start() }
    }

    func refresh() async {
        async let system = systemSampler.sample()
        do {
            groups = try await processMonitor.sample()
            errorMessage = nil
            checkHighUsage()
        } catch {
            errorMessage = "Could not read the process list. \(error.localizedDescription)"
        }
        record(await system)
    }

    private func record(_ new: SystemSnapshot) {
        // The very first CPU reading has nothing to compare with and is always zero.
        if snapshot != nil {
            history.append(UsagePoint(date: new.date, cpu: new.cpuUsage, memory: new.memory.fraction))
            history.removeAll { new.date.timeIntervalSince($0.date) > Self.historyLength }
        }
        snapshot = new
    }

    private func checkHighUsage() {
        guard settings.alertsEnabled else { return }
        detector
            .update(groups, threshold: settings.alertThreshold, duration: Double(settings.alertMinutes) * 60)
            .forEach(onHighUsage)
    }
}
