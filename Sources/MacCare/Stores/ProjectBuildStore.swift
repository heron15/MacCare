// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import MacCareCore
import Observation

/// Build folders and packages of the user's projects, by technology. Scans only when a page opens.
@MainActor
@Observable
final class ProjectBuildStore {
    struct Project: Identifiable {
        let path: String
        let builds: [ProjectBuild]

        var id: String { path }
        var name: String { (path as NSString).lastPathComponent }
        var size: Int64 { builds.totalSize }
        var removable: [ProjectBuild] { builds.filter { $0.item.blockedReason == nil } }
        var blockedReason: String? { removable.isEmpty ? builds.first?.item.blockedReason : nil }
        var lastChanged: Date? { builds.compactMap(\.item.lastModified).max() }
    }

    struct Progress: Equatable {
        var completed = 0
        let total: Int
    }

    private(set) var projects: [ProjectKind: [Project]] = [:]
    private(set) var selection: Set<ProjectBuild.ID> = []
    private(set) var scanning: ProjectKind?
    private(set) var cleaning: Progress?
    var report: CleanupReport?
    /// Called with the paths that no longer exist.
    @ObservationIgnored var onRemove: (Set<String>) -> Void = { _ in }

    @ObservationIgnored private let service: CleanupService
    @ObservationIgnored private let settings: SettingsStore
    /// The project folders each kind was scanned with.
    private var scannedRoots: [ProjectKind: [String]] = [:]
    @ObservationIgnored private var scanID = 0

    init(service: CleanupService = CleanupService(), settings: SettingsStore) {
        self.service = service
        self.settings = settings
    }

    // MARK: - Derived state

    var hasFolders: Bool { !settings.projectRoots.isEmpty }

    func hasScanned(_ kind: ProjectKind) -> Bool { scannedRoots[kind] != nil }
    func builds(of kind: ProjectKind) -> [ProjectBuild] { projects[kind, default: []].flatMap(\.builds) }
    func selected(of kind: ProjectKind) -> [ProjectBuild] { builds(of: kind).filter { selection.contains($0.id) } }

    // MARK: - Selection

    func isSelected(_ builds: [ProjectBuild]) -> Bool { !builds.isEmpty && builds.allSatisfy { selection.contains($0.id) } }

    func setSelected(_ isSelected: Bool, _ builds: [ProjectBuild]) {
        let ids = builds.filter { $0.item.blockedReason == nil }.map(\.id)
        if isSelected { selection.formUnion(ids) } else { selection.subtract(ids) }
    }

    /// Replaces the selection of this kind.
    func select(of kind: ProjectKind, where isIncluded: (ProjectBuild) -> Bool) {
        setSelected(false, builds(of: kind))
        setSelected(true, builds(of: kind).filter(isIncluded))
    }

    // MARK: - Actions

    func scanIfNeeded(_ kind: ProjectKind) async {
        if scannedRoots[kind] != settings.projectRoots { await scan(kind) }
    }

    /// Stops when the calling task is cancelled, for example because the page closed.
    func scan(_ kind: ProjectKind) async {
        guard cleaning == nil else { return }
        scanID += 1
        let id = scanID
        let roots = settings.projectRoots
        setSelected(false, builds(of: kind))
        projects[kind] = []
        scannedRoots[kind] = nil
        scanning = kind

        var found: [ProjectBuild] = []
        for await build in service.scanProjects(of: kind, projectRoots: roots) {
            guard id == scanID else { return }
            found.append(build)
            projects[kind] = Self.grouped(found)
        }
        guard id == scanID else { return }
        scanning = nil
        // A list that is not complete would look like the whole result.
        if Task.isCancelled { projects[kind] = [] } else { scannedRoots[kind] = roots }
    }

    func removeSelected(of kind: ProjectKind) async {
        let targets = selected(of: kind).map(\.item)
        guard cleaning == nil, scanning == nil, !targets.isEmpty else { return }
        cleaning = Progress(total: targets.count)

        let result = await service.remove(targets, projectRoots: settings.projectRoots) { [weak self] completed in
            Task { @MainActor in self?.cleaning?.completed = completed }
        }
        cleaning = nil
        forget(result.removedPaths)
        onRemove(result.removedPaths)
        report = result
    }

    /// Drops folders that were removed here or on another page.
    func forget(_ paths: Set<String>) {
        selection.subtract(paths)
        for (kind, list) in projects where list.contains(where: { $0.builds.contains { paths.contains($0.id) } }) {
            projects[kind] = Self.grouped(list.flatMap(\.builds).filter { !paths.contains($0.id) })
        }
    }

    /// Largest first.
    private static func grouped(_ builds: [ProjectBuild]) -> [Project] {
        Dictionary(grouping: builds, by: \.projectPath)
            .map { Project(path: $0, builds: $1.sorted { $0.item.size > $1.item.size }) }
            .sorted { ($0.size, $1.path) > ($1.size, $0.path) }
    }
}

extension Sequence<ProjectBuild> {
    var totalSize: Int64 { reduce(0) { $0 + $1.item.size } }
}
