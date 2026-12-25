// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore

/// The stores behind Dev Tools, and what Quick Search can find.
@MainActor
final class DevToolStores {
    let ports = PortsStore()
    let toolbox = ToolboxStore()
    let devices: DevicesStore
    let projects: ProjectsStore
    let images = ImageToolsStore()
    let env = EnvStore()
    let webhooks = WebhookStore()
    let sites: SiteStore
    let awake = AwakeStore()

    init(settings: SettingsStore, notifications: NotificationService, screenshotFolder: @escaping () -> String) {
        devices = DevicesStore(screenshotFolder: screenshotFolder)
        projects = ProjectsStore(settings: settings)
        sites = SiteStore(notifications: notifications)
    }
}

extension AppEnvironment {
    /// Known without looking anything up.
    func searchItems() -> [SearchItem] {
        let actions = tools.tools.availableActions.filter { $0 != .quickSearch }.map { action in
            SearchItem(id: "action-\(action.rawValue)", title: action.title, kind: "Action", symbol: action.symbol) { [tools] in tools.tools.perform(action) }
        }
        let awake = dev.awake
        let toggle = SearchItem(
            id: "awake", title: awake.isActive ? "Let the Mac sleep" : "Keep awake for 1 hour", kind: "Action", symbol: DevToolID.awake.symbol, keywords: DevToolID.awake.keywords
        ) {
            if awake.isActive { awake.stop() } else { awake.start(for: .seconds(3600)) }
            Toast.shared.show(awake.isActive ? "Your Mac stays awake for 1 hour" : "Your Mac sleeps as usual")
        }
        let devTools = DevToolID.allCases.map { page(.devTool($0), kind: "Dev Tool", symbol: $0.symbol, keywords: $0.keywords) }
        let cleaners = (CleanerID.general + CleanerID.projects).map { page(.cleaner($0), kind: "Cleaner", symbol: $0.symbol, keywords: "clean delete space build") }
        let converters = ConverterID.allCases.map { page(.converter($0), kind: "Converter", symbol: $0.symbol, keywords: $0.keywords) }
        let sections = (AppSection.care + AppSection.tools + [.about]).map { page(.section($0), kind: "Page", symbol: $0.symbol) }
        return actions + [toggle] + devTools + cleaners + converters + sections
    }

    private func page(_ destination: AppDestination, kind: String, symbol: String, keywords: String = "") -> SearchItem {
        SearchItem(id: "page-\(destination)", title: destination.title, kind: kind, symbol: symbol, keywords: keywords) { [router] in
            router.open(destination)
            MainWindow.show()
        }
    }

    /// Projects and open ports, read each time the search opens.
    func slowSearchItems() async -> [SearchItem] {
        async let refreshedPorts: Void = dev.ports.refresh()
        if !dev.projects.hasLoaded { await dev.projects.load() }
        await refreshedPorts
        let projects = dev.projects
        let projectItems = projects.projects.map { project in
            SearchItem(id: "project-\(project.id)", title: project.name, kind: "Project", symbol: "folder", keywords: project.kinds.map(\.title).joined(separator: " ")) {
                projects.open(project)
            }
        }
        let portItems = dev.ports.ports.filter { !$0.protection.isProtected }.map { port in
            let name = [port.tool?.displayName ?? port.programName, port.projectName].compactMap(\.self).joined(separator: " · ")
            return SearchItem(id: "port-\(port.id)", title: "Port \(port.port)", kind: name, symbol: "network", keywords: "localhost \(port.programName)") {
                if let url = URL(string: "http://localhost:\(port.port)") { NSWorkspace.shared.open(url) }
            }
        }
        return projectItems + portItems
    }
}
