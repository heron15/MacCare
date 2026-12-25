// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import MacCareCore
import Observation

/// Version, builds and signing keys of the user's Flutter apps. Reads them only while the page is visible.
@MainActor
@Observable
final class FlutterReleaseStore {
    struct App: Identifiable, Equatable {
        let path: String

        var id: String { path }
        var name: String { (path as NSString).lastPathComponent }
    }

    private static let selectionPreference = Preference(key: "flutter.project", defaultValue: "")

    private(set) var apps: [App] = []
    private(set) var hasLoaded = false
    private(set) var info = FlutterProjectInfo()
    private(set) var keys: [SigningKey] = []
    private(set) var isReadingKeys = false
    private(set) var problem: String?
    private(set) var keyProblem: String?
    var selection: String { didSet { if selection != oldValue { selectionChanged() } } }

    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let reader = FlutterReleaseReader()

    init(settings: SettingsStore) {
        self.settings = settings
        selection = Self.selectionPreference.load()
    }

    var selected: App? { apps.first { $0.path == selection } }
    var canReadKeys: Bool { reader.canReadKeys }
    var hasFolders: Bool { !settings.projectRoots.isEmpty }

    /// Finds the apps once, then follows the chosen one, so a finished build shows up by itself.
    func watch() async {
        await loadApps()
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(5), tolerance: .seconds(1))
        }
    }

    func loadApps() async {
        let projects = await ProjectFinder(roots: settings.projectRoots).find()
        guard !Task.isCancelled else { return }
        let found = projects.flatMap(\.packages).filter { $0.kind == .flutter }.map { App(path: $0.path) }
        if found != apps { apps = found }
        if selected == nil { selection = apps.first?.path ?? "" }
        hasLoaded = true
    }

    func refresh() async {
        guard let app = selected else { return }
        let new = await reader.info(of: app.path)
        guard !Task.isCancelled, app.path == selection else { return }
        if new != info { info = new }
    }

    func raise(_ part: PubspecVersion.Part) async {
        guard let app = selected else { return }
        do {
            let version = try await reader.raise(part, in: app.path)
            problem = nil
            Toast.shared.show("\(app.name) is now \(version.description)")
        } catch {
            problem = error.localizedDescription
        }
        await refresh()
    }

    /// In Terminal, so the user sees what Flutter says and can answer its questions.
    func build(_ kind: FlutterArtifact.Kind) {
        guard let app = selected else { return }
        Terminal.open(at: app.path, command: kind.command)
    }

    func readKeys() async {
        guard let app = selected, !isReadingKeys else { return }
        isReadingKeys = true
        defer { isReadingKeys = false }
        do {
            let found = try await reader.keys(of: app.path)
            guard app.path == selection else { return }
            keys = found
            keyProblem = found.isEmpty ? "No signing key found. The debug key appears after the first Android build." : nil
        } catch {
            keyProblem = error.localizedDescription
        }
    }

    private func selectionChanged() {
        Self.selectionPreference.save(selection)
        info = FlutterProjectInfo()
        keys = []
        problem = nil
        keyProblem = nil
        Task { await refresh() }
    }
}
