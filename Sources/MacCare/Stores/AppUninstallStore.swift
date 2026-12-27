// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import Observation

/// The apps that can be removed, and the one whose files are being looked at.
@MainActor
@Observable
final class AppUninstallStore {
    enum Order: String, CaseIterable, Identifiable {
        case size, name, lastUsed

        var id: Self { self }

        var title: String {
            switch self {
            case .size: "Largest first"
            case .name: "By name"
            case .lastUsed: "Longest unused first"
            }
        }
    }

    /// An app the user is about to remove, with what it keeps elsewhere.
    struct Candidate: Identifiable {
        let app: InstalledApp
        var leftovers: [AppLeftover] = []
        var selection: Set<AppLeftover.ID> = []
        var isLoading = true
        var isRunning = false

        var id: String { app.id }
    }

    private static let parallelChecks = 4

    private(set) var apps: [InstalledApp] = []
    private(set) var sizes: [InstalledApp.ID: Int64] = [:]
    private(set) var lastUsed: [InstalledApp.ID: Date] = [:]
    private(set) var hasLoaded = false
    private(set) var isRemoving = false
    var order = Order.size
    var candidate: Candidate?
    var report: CleanupReport?

    @ObservationIgnored private let uninstaller = AppUninstaller()

    var sorted: [InstalledApp] {
        switch order {
        case .name: apps
        case .size: apps.sorted { sizes[$0.id, default: 0] > sizes[$1.id, default: 0] }
        case .lastUsed: apps.sorted { lastUsed[$0.id] ?? .distantPast < lastUsed[$1.id] ?? .distantPast }
        }
    }

    /// Lists the apps and measures them a few at a time. Sizes that are known are kept, so coming back is instant.
    func load() async {
        let found = await uninstaller.apps()
        guard !Task.isCancelled else { return }
        if found != apps { apps = found }
        sizes = sizes.filter { entry in found.contains { $0.id == entry.key } }
        hasLoaded = true

        let uninstaller = uninstaller
        await withTaskGroup(of: (InstalledApp.ID, Int64, Date?).self) { group in
            for (index, app) in found.filter({ sizes[$0.id] == nil }).enumerated() {
                if index >= Self.parallelChecks, let result = await group.next() { save(result) }
                if Task.isCancelled { return }
                group.addTask { (app.id, await uninstaller.size(of: app), await uninstaller.lastUsed(app)) }
            }
            for await result in group { save(result) }
        }
    }

    private func save(_ result: (InstalledApp.ID, Int64, Date?)) {
        guard !Task.isCancelled else { return }
        sizes[result.0] = result.1
        lastUsed[result.0] = result.2
    }

    // MARK: - Removing

    func choose(_ app: InstalledApp) {
        candidate = Candidate(app: app, isRunning: Self.isRunning(app))
        Task {
            let found = await uninstaller.leftovers(of: app, among: apps)
            guard candidate?.id == app.id else { return }
            candidate?.leftovers = found
            candidate?.selection = Set(found.lazy.filter { $0.isCertain && !$0.needsAdministrator }.map(\.id))
            candidate?.isLoading = false
        }
    }

    func setSelected(_ isSelected: Bool, leftover: AppLeftover) {
        if isSelected { candidate?.selection.insert(leftover.id) } else { candidate?.selection.remove(leftover.id) }
    }

    /// Follows whether the app is open while its sheet is shown.
    func watchCandidate() async {
        while !Task.isCancelled, let app = candidate?.app {
            let isRunning = Self.isRunning(app)
            if candidate?.isRunning != isRunning { candidate?.isRunning = isRunning }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    /// Asks the app to close, as its Quit menu does.
    func quitCandidate() {
        guard let app = candidate?.app else { return }
        NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).forEach { $0.terminate() }
    }

    var selectedSize: Int64 {
        guard let candidate else { return 0 }
        return sizes[candidate.app.id, default: 0] + candidate.leftovers.filter { candidate.selection.contains($0.id) }.reduce(0) { $0 + $1.size }
    }

    func removeCandidate() async {
        guard let candidate, !isRemoving, !candidate.isLoading else { return }
        isRemoving = true
        let result = await uninstaller.remove(candidate.app, leftovers: candidate.leftovers.filter { candidate.selection.contains($0.id) }, among: apps)
        isRemoving = false
        self.candidate = nil
        if result.removedPaths.contains(candidate.app.path) {
            apps.removeAll { $0.id == candidate.app.id }
            sizes[candidate.app.id] = nil
        }
        report = result
    }

    private static func isRunning(_ app: InstalledApp) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).isEmpty
    }
}
