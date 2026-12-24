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
    let docker = DockerStore()
    let router = AppRouter()
    let tools = ToolCoordinator()

    init() {
        let settings = SettingsStore()
        let notifications = NotificationService()
        let monitor = MonitorStore(settings: settings) { notifications.sendHighUsageAlert(for: $0) }

        self.settings = settings
        self.monitor = monitor
        processActions = ProcessActionStore { await monitor.refresh() }
        cleanup = CleanupStore(settings: settings)
    }

    func start() {
        monitor.start()
        tools.activate()
    }
}

extension View {
    func appEnvironment(_ environment: AppEnvironment) -> some View {
        self.environment(environment.settings)
            .environment(environment.monitor)
            .environment(environment.processActions)
            .environment(environment.cleanup)
            .environment(environment.docker)
            .environment(environment.router)
            .environment(environment.tools.tools)
            .environment(environment.tools.clipboard)
            .environment(environment.tools.screenshots)
            .environment(environment.tools.texts)
            .environment(environment.tools.recorder)
            .environment(environment.tools.colors)
            .environment(environment.tools.shelf)
            .environment(environment.tools.network)
    }
}
