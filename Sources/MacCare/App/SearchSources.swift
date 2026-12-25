// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore

/// What Quick Search can find. Everything is read when the search opens, and nothing is kept after it closes.
extension AppEnvironment {
    func searchSources() -> SearchSources {
        SearchSources(
            ready: { [unowned self] in searchItems() },
            slow: [
                { [unowned self] in await appItems() },
                { [unowned self] in await projectItems() },
                { [unowned self] in await portItems() },
                { [unowned self] in await serviceItems() },
            ],
            typed: { [unowned self] in await typedItems($0) }
        )
    }

    // MARK: - Known right away

    private func searchItems() -> [SearchItem] {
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
        let system = SystemAction.allCases.map { action in
            SearchItem(id: "system-\(action.rawValue)", title: action.title, kind: "Mac", symbol: action.symbol, keywords: action.keywords) {
                Task { if let message = await action.perform() { Toast.shared.show(message) } }
            }
        }
        return actions + [toggle] + snippetItems() + linkItems() + devTools + cleaners + converters + sections + system + folderItems()
    }

    private func page(_ destination: AppDestination, kind: String, symbol: String, keywords: String = "") -> SearchItem {
        SearchItem(id: "page-\(destination)", title: destination.title, kind: kind, symbol: symbol, keywords: keywords) { [router] in
            router.open(destination)
            MainWindow.show()
        }
    }

    private func snippetItems() -> [SearchItem] {
        let snippets = tools.snippets
        return snippets.snippets.map { snippet in
            SearchItem(id: "snippet-\(snippet.id)", title: snippet.title, kind: "Snippet \(snippet.shortcut)", symbol: ToolID.snippets.symbol, keywords: snippet.shortcut) {
                Task {
                    // Gives the window the user was typing in a moment to become key again.
                    try? await Task.sleep(for: .milliseconds(80))
                    snippets.insert(snippet)
                }
            }
        }
    }

    private func linkItems() -> [SearchItem] {
        let tunnels = dev.tunnels
        return tunnels.links.keys.sorted().map { port in
            SearchItem(id: "unshare-\(port)", title: "Stop the public link of port \(port)", kind: "Action", symbol: "link.badge.plus", keywords: "tunnel share close") {
                tunnels.stop(port: port)
                Toast.shared.show("Port \(port) is no longer shared")
            }
        }
    }

    private func folderItems() -> [SearchItem] {
        let folders: [(String, FileManager.SearchPathDirectory)] = [
            ("Downloads", .downloadsDirectory), ("Desktop", .desktopDirectory), ("Documents", .documentDirectory), ("Applications", .applicationDirectory),
        ]
        let found = folders.compactMap { name, directory in
            FileManager.default.urls(for: directory, in: directory == .applicationDirectory ? .localDomainMask : .userDomainMask).first.map { (name, $0) }
        }
        return (found + [("Home", URL.homeDirectory)]).map { name, url in
            SearchItem(id: "folder-\(name)", title: name, kind: "Folder", symbol: "folder", iconPath: url.path) { NSWorkspace.shared.open(url) }
        }
    }

    // MARK: - Read when the search opens

    private func appItems() async -> [SearchItem] {
        await FileSearch().apps().map { app in
            SearchItem(id: "app-\(app.path)", title: app.name, kind: "App", symbol: "app", iconPath: app.path) {
                NSWorkspace.shared.open(URL(fileURLWithPath: app.path))
            }
        }
    }

    private func projectItems() async -> [SearchItem] {
        let projects = dev.projects
        if !projects.hasLoaded { await projects.load() }
        return projects.projects.map { project in
            SearchItem(id: "project-\(project.id)", title: project.name, kind: "Project", symbol: "folder", keywords: project.kinds.map(\.title).joined(separator: " ")) {
                projects.open(project)
            }
        }
    }

    private func portItems() async -> [SearchItem] {
        await dev.ports.refresh()
        let (tunnels, canShare) = (dev.tunnels, dev.tunnels.isInstalled)
        return dev.ports.ports.filter { !$0.protection.isProtected }.flatMap { port -> [SearchItem] in
            let name = [port.tool?.displayName ?? port.programName, port.projectName].compactMap(\.self).joined(separator: " · ")
            var items = [
                SearchItem(id: "port-\(port.id)", title: "Port \(port.port)", kind: name, symbol: "network", keywords: "localhost open \(port.programName)") {
                    if let url = URL(string: "http://localhost:\(port.port)") { NSWorkspace.shared.open(url) }
                },
                SearchItem(id: "stop-\(port.id)", title: "Stop port \(port.port)", kind: name, symbol: "stop.circle", keywords: "kill quit close free \(port.programName)") { [unowned self] in
                    stop(port)
                },
            ]
            if canShare, tunnels.links[port.port] == nil {
                items.append(SearchItem(id: "share-\(port.id)", title: "Share port \(port.port) with a public link", kind: name, symbol: "link", keywords: "tunnel internet client") { [unowned self] in
                    tunnels.start(port: port.port)
                    showPorts()
                })
            }
            return items
        }
    }

    private func showPorts() {
        router.open(.devTool(.ports))
        MainWindow.show()
    }

    /// Stopping a program is always confirmed first, so this opens the same question the Ports page asks.
    private func stop(_ port: ListeningPort) {
        showPorts()
        Task {
            await monitor.refresh()
            guard let group = monitor.groups.first(where: { $0.members.contains { $0.pid == port.pid } }) else { return }
            processActions.request(.quit, for: group)
        }
    }

    private func serviceItems() async -> [SearchItem] {
        let services = dev.services
        if !services.hasLoaded { await services.refresh() }
        let symbol = DevToolID.services.symbol
        let background = services.list.services.map { service in
            let action: ServiceAction = service.state == .running ? .stop : .start
            return SearchItem(id: "service-\(service.id)", title: "\(action == .stop ? "Stop" : "Start") \(service.name)", kind: "Service", symbol: symbol, keywords: "brew homebrew") {
                Task { await services.perform(action, on: service) }
            }
        }
        let containers = services.list.containers.map { container in
            let action: ServiceAction = container.isRunning ? .stop : .start
            return SearchItem(id: "container-\(container.id)", title: "\(action == .stop ? "Stop" : "Start") \(container.name)", kind: "Container", symbol: symbol, keywords: "docker \(container.image)") {
                Task { await services.perform(action, on: container) }
            }
        }
        return background + containers
    }

    // MARK: - Looked up for the typed text

    private func typedItems(_ text: String) async -> [SearchItem] {
        async let files = FileSearch().files(named: text)
        let copies = tools.tools.enabled.contains(.clipboard) ? await tools.clipboard.texts(matching: text, limit: 4) : []
        let copyItems = copies.map { copy in
            SearchItem(id: "copy-\(copy.id)", title: copy.preview.trimmingCharacters(in: .whitespacesAndNewlines), kind: "Paste copy", symbol: ToolID.clipboard.symbol) { [tools] in
                tools.paste(copy)
            }
        }
        let fileItems = await files.map { path in
            let url = URL(fileURLWithPath: path)
            return SearchItem(id: "file-\(path)", title: url.lastPathComponent, kind: Format.homeRelative(url.deletingLastPathComponent().path), symbol: "doc", iconPath: path) {
                NSWorkspace.shared.open(url)
            }
        }
        return copyItems + fileItems
    }
}
