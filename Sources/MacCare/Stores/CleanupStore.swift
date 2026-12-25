// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import MacCareCore
import Observation

@MainActor
@Observable
final class CleanupStore {
    enum Phase: Equatable {
        case idle
        case scanning
        case ready
        case cleaning(completed: Int, total: Int)
    }

    struct Section: Identifiable {
        let rule: CleanupRule
        let items: [CleanupItem]

        var id: String { rule.id }
        var size: Int64 { items.reduce(0) { $0 + $1.size } }
        var removableItems: [CleanupItem] { items.filter { $0.blockedReason == nil } }
    }

    private(set) var phase: Phase = .idle
    private(set) var items: [CleanupItem] = []
    private(set) var selection: Set<CleanupItem.ID> = []
    private(set) var needsFullDiskAccess = false
    var report: CleanupReport?
    /// Called with the paths that no longer exist.
    @ObservationIgnored var onRemove: (Set<String>) -> Void = { _ in }

    @ObservationIgnored private let service: CleanupService
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private var scanTask: Task<Void, Never>?

    init(service: CleanupService = CleanupService(), settings: SettingsStore) {
        self.service = service
        self.settings = settings
    }

    // MARK: - Derived state

    var isBusy: Bool {
        switch phase {
        case .scanning, .cleaning: true
        case .idle, .ready: false
        }
    }

    var totalSize: Int64 { items.reduce(0) { $0 + $1.size } }
    var selectedItems: [CleanupItem] { items.filter { selection.contains($0.id) } }

    func sections(in category: CleanupCategory) -> [Section] {
        let byRule = Dictionary(grouping: items, by: \.ruleID)
        return CleanupCatalog.rules
            .filter { $0.category == category }
            .compactMap { rule in
                byRule[rule.id].map { Section(rule: rule, items: $0.sorted { $0.size > $1.size }) }
            }
            .sorted { $0.size > $1.size }
    }

    func selectedSize(removal: RemovalMethod) -> Int64 {
        selectedItems
            .filter { CleanupCatalog.rule($0.ruleID)?.removal == removal }
            .reduce(0) { $0 + $1.size }
    }

    // MARK: - Selection

    func isSelected(_ item: CleanupItem) -> Bool { selection.contains(item.id) }

    func setSelected(_ isSelected: Bool, items: [CleanupItem]) {
        let ids = items.filter { $0.blockedReason == nil }.map(\.id)
        if isSelected { selection.formUnion(ids) } else { selection.subtract(ids) }
    }

    func selectSafeItems() {
        selection = Set(items.filter(isSafe).map(\.id))
    }

    func clearSelection() { selection = [] }

    private func isSafe(_ item: CleanupItem) -> Bool {
        item.blockedReason == nil && CleanupCatalog.rule(item.ruleID)?.safety == .safe
    }

    // MARK: - Actions

    func scan() {
        guard !isBusy else { return }
        items = []
        selection = []
        needsFullDiskAccess = false
        phase = .scanning

        scanTask = Task {
            for await event in service.scan(projectRoots: settings.projectRoots) {
                switch event {
                case let .found(item):
                    items.append(item)
                    if isSafe(item) { selection.insert(item.id) }
                case .accessDenied:
                    needsFullDiskAccess = true
                }
            }
            phase = .ready
        }
    }

    func cancelScan() { scanTask?.cancel() }

    func removeSelected() async {
        let targets = selectedItems
        guard !isBusy, !targets.isEmpty else { return }
        phase = .cleaning(completed: 0, total: targets.count)

        let result = await service.remove(targets, projectRoots: settings.projectRoots) { [weak self] completed in
            Task { @MainActor in
                guard let self, case .cleaning = self.phase else { return }
                self.phase = .cleaning(completed: completed, total: targets.count)
            }
        }
        forget(result.removedPaths)
        onRemove(result.removedPaths)
        report = result
        phase = .ready
    }

    /// Drops items that were removed here or on another page.
    func forget(_ paths: Set<String>) {
        items.removeAll { paths.contains($0.path) }
        selection.subtract(paths)
    }
}
