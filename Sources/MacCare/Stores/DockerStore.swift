// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import Observation

@MainActor
@Observable
final class DockerStore {
    enum Phase: Equatable {
        case checking
        case notInstalled
        case stopped
        case starting
        case ready
        case cleaning
        case failed(String)
    }

    private static let startTimeout: Duration = .seconds(120)

    private(set) var phase: Phase = .checking
    private(set) var contents = DockerReport.empty
    private(set) var selection: Set<DockerJunk.ID> = []
    var report: CleanupReport?

    @ObservationIgnored private let service: DockerService
    @ObservationIgnored private var isScanning = false

    init(service: DockerService = DockerService()) {
        self.service = service
    }

    var selectedItems: [DockerJunk] { contents.junk.filter { selection.contains($0.id) } }
    var selectedSize: Int64 { selectedItems.reduce(0) { $0 + $1.size } }

    func isSelected(_ item: DockerJunk) -> Bool { selection.contains(item.id) }

    func setSelected(_ isSelected: Bool, item: DockerJunk) {
        if isSelected { selection.insert(item.id) } else { selection.remove(item.id) }
    }

    /// Checks whether Docker runs and, if so, lists what can be cleaned.
    func scan() async {
        guard !isScanning, phase != .starting, phase != .cleaning else { return }
        phase = .checking
        await load()
    }

    /// Opens Docker, waits until its engine answers and then scans.
    func openAndScan() async {
        guard phase == .stopped else { return }
        phase = .starting
        guard await service.openApp() else {
            phase = .failed("Docker could not be opened. Open it yourself and scan again.")
            return
        }
        let clock = ContinuousClock()
        let deadline = clock.now + Self.startTimeout
        while clock.now < deadline {
            if await service.state() == .running { return await load() }
            try? await Task.sleep(for: .seconds(2))
        }
        phase = .failed("Docker is taking long to start. Check its window for a message, then scan again.")
    }

    func removeSelected() async {
        let targets = selectedItems
        guard phase == .ready, !targets.isEmpty else { return }
        phase = .cleaning
        report = await service.remove(targets)
        await load()
    }

    private func load() async {
        isScanning = true
        defer { isScanning = false }
        switch await service.state() {
        case .notInstalled: phase = .notInstalled
        case .stopped: phase = .stopped
        case .running:
            do {
                contents = try await service.scan()
                selection = Set(contents.junk.filter { $0.safety == .safe }.map(\.id))
                phase = .ready
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }
}
