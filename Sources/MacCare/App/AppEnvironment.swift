// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

/// Creates every store once and connects them. The only place that knows the concrete services.
@MainActor
final class AppEnvironment {
    let settings: SettingsStore
    let monitor: MonitorStore
    let processActions: ProcessActionStore
    let cleanup: CleanupStore
    let projectBuilds: ProjectBuildStore
    let docker = DockerStore()
    let router = AppRouter()
    let whatsApp = WhatsAppStore()
    let largeFiles = LargeFilesStore()
    let appUninstall = AppUninstallStore()
    let converter = ConverterStore()
    let rename = RenameStore()
    let tools = ToolCoordinator()
    let dev: DevToolStores
    let updates: UpdateStore

    init() {
        let settings = SettingsStore()
        let notifications = NotificationService()
        let monitor = MonitorStore(settings: settings) { notifications.sendHighUsageAlert(for: $0) }

        self.settings = settings
        self.monitor = monitor
        updates = UpdateStore(notifications: notifications)
        processActions = ProcessActionStore { await monitor.refresh() }
        let cleanup = CleanupStore(settings: settings)
        let projectBuilds = ProjectBuildStore(settings: settings)
        // Both pages list project folders, so what one removes disappears from the other.
        cleanup.onRemove = { [weak projectBuilds] in projectBuilds?.forget($0) }
        projectBuilds.onRemove = { [weak cleanup] in cleanup?.forget($0) }
        self.cleanup = cleanup
        self.projectBuilds = projectBuilds
        let screenshots = tools.screenshots
        dev = DevToolStores(settings: settings, notifications: notifications) { screenshots.settings.folder }
    }

    func start() {
        monitor.start()
        tools.connectSearch(searchSources())
        tools.activate()
        dev.sites.restart()
        updates.start()
    }
}

extension View {
    func appEnvironment(_ environment: AppEnvironment) -> some View {
        self.environment(environment.settings)
            .environment(environment.monitor)
            .environment(environment.processActions)
            .environment(environment.cleanup)
            .environment(environment.projectBuilds)
            .environment(environment.docker)
            .environment(environment.router)
            .environment(environment.updates)
            .environment(environment.tools.tools)
            .environment(environment.tools.clipboard)
            .environment(environment.tools.screenshots)
            .environment(environment.tools.texts)
            .environment(environment.tools.recorder)
            .environment(environment.tools.colors)
            .environment(environment.tools.shelf)
            .environment(environment.tools.snippets)
            .environment(environment.tools.network)
            .environment(environment.whatsApp)
            .environment(environment.largeFiles)
            .environment(environment.appUninstall)
            .environment(environment.converter)
            .environment(environment.rename)
            .environment(environment.dev.ports)
            .environment(environment.dev.toolbox)
            .environment(environment.dev.devices)
            .environment(environment.dev.deviceLog)
            .environment(environment.dev.deviceFiles)
            .environment(environment.dev.projects)
            .environment(environment.dev.images)
            .environment(environment.dev.env)
            .environment(environment.dev.webhooks)
            .environment(environment.dev.sites)
            .environment(environment.dev.awake)
            .environment(environment.dev.tunnels)
            .environment(environment.dev.services)
            .environment(environment.dev.identity)
            .environment(environment.dev.flutter)
            .environment(environment.dev.flutterCode)
            .environment(environment.dev.flutterRun)
            .environment(environment.dev.appShare)
    }
}
