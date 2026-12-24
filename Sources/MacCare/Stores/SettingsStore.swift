// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Observation
import ServiceManagement

@MainActor
@Observable
final class SettingsStore {
    private enum Key {
        static let staysInMenuBar = "staysInMenuBar"
        static let alertsEnabled = "alertsEnabled"
        static let alertThreshold = "alertThreshold"
        static let alertMinutes = "alertMinutes"
        static let projectRoots = "projectRoots"
    }

    @ObservationIgnored private let defaults: UserDefaults

    /// ⌘Q closes the window and leaves the menu bar and tools running.
    var staysInMenuBar: Bool { didSet { defaults.set(staysInMenuBar, forKey: Key.staysInMenuBar) } }
    var alertsEnabled: Bool { didSet { defaults.set(alertsEnabled, forKey: Key.alertsEnabled) } }
    /// Percent of one core.
    var alertThreshold: Double { didSet { defaults.set(alertThreshold, forKey: Key.alertThreshold) } }
    var alertMinutes: Int { didSet { defaults.set(alertMinutes, forKey: Key.alertMinutes) } }
    private(set) var projectRoots: [String] { didSet { defaults.set(projectRoots, forKey: Key.projectRoots) } }
    private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
    private(set) var errorMessage: String?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [Key.staysInMenuBar: true, Key.alertsEnabled: true, Key.alertThreshold: 100.0, Key.alertMinutes: 3])
        staysInMenuBar = defaults.bool(forKey: Key.staysInMenuBar)
        alertsEnabled = defaults.bool(forKey: Key.alertsEnabled)
        alertThreshold = defaults.double(forKey: Key.alertThreshold)
        alertMinutes = defaults.integer(forKey: Key.alertMinutes)
        projectRoots = defaults.stringArray(forKey: Key.projectRoots) ?? Self.defaultProjectRoots()
    }

    func addProjectRoot(_ url: URL) {
        let path = url.path(percentEncoded: false).trimmingSuffix("/")
        let home = NSHomeDirectory()
        guard path.hasPrefix(home + "/") else {
            errorMessage = "Choose a folder inside your home folder."
            return
        }
        errorMessage = nil
        if !projectRoots.contains(path) { projectRoots.append(path) }
    }

    func removeProjectRoot(_ path: String) {
        projectRoots.removeAll { $0 == path }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            errorMessage = nil
        } catch {
            errorMessage = "Could not change the login item: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    private static func defaultProjectRoots() -> [String] {
        ["Development", "Developer", "Projects", "Code"]
            .map { NSHomeDirectory() + "/" + $0 }
            .filter(FileManager.default.fileExists)
    }
}

private extension String {
    func trimmingSuffix(_ suffix: String) -> String {
        hasSuffix(suffix) ? String(dropLast(suffix.count)) : self
    }
}
