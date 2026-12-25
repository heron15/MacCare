// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import Observation

/// The user's projects and their Git state. Read when the page opens, not in the background.
@MainActor
@Observable
final class ProjectsStore {
    private static let editorPreference = Preference(key: "projects.editor", defaultValue: "")
    private static let parallelChecks = 4

    private(set) var projects: [Project] = []
    private(set) var statuses: [Project.ID: GitStatus] = [:]
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    private(set) var editors: [Editors.Editor] = []
    var editorID: String { didSet { Self.editorPreference.save(editorID) } }

    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let git = GitClient()

    init(settings: SettingsStore) {
        self.settings = settings
        editorID = Self.editorPreference.load()
    }

    var editor: Editors.Editor? { editors.first { $0.id == editorID } ?? editors.first }
    var hasFolders: Bool { !settings.projectRoots.isEmpty }

    func needsAttention(_ project: Project) -> Bool {
        guard let status = statuses[project.id] else { return false }
        return status.changedFiles > 0 || status.ahead > 0
    }

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        editors = Editors.installed()
        projects = await ProjectFinder(roots: settings.projectRoots).find()
        hasLoaded = true
        statuses = statuses.filter { entry in projects.contains { $0.id == entry.key } }

        // A few at a time, so a folder full of projects does not start dozens of programs at once.
        let git = git
        await withTaskGroup(of: (Project.ID, GitStatus?).self) { group in
            for (index, project) in projects.filter(\.isRepository).enumerated() {
                if index >= Self.parallelChecks, let result = await group.next() { save(result) }
                if Task.isCancelled { return }
                group.addTask { (project.id, await git.status(of: project.path)) }
            }
            for await result in group { save(result) }
        }
    }

    private func save(_ result: (Project.ID, GitStatus?)) {
        if statuses[result.0] != result.1 { statuses[result.0] = result.1 }
    }

    // MARK: - Actions

    func open(_ project: Project) {
        if let editor { Editors.open(project.path, in: editor) } else { showInFinder(project) }
    }

    func showInFinder(_ project: Project) { NSWorkspace.shared.open(URL(fileURLWithPath: project.path)) }

    func openTerminal(at folder: String, command: String? = nil) { Terminal.open(at: folder, command: command) }
}

@MainActor
enum Terminal {
    /// Opens a Terminal window in the folder and runs the command there, if any.
    static func open(at folder: String, command: String? = nil) {
        do {
            let script = try TerminalScript.write(command: command, folder: folder)
            NSWorkspace.shared.open([script], withApplicationAt: URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app"), configuration: NSWorkspace.OpenConfiguration())
        } catch {
            Toast.shared.show("Terminal could not be opened", icon: .symbol("exclamationmark.triangle"))
        }
    }
}
