// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore

/// The stores behind Dev Tools, and what Quick Search can find.
@MainActor
final class DevToolStores {
    let ports = PortsStore()
    let toolbox = ToolboxStore()
    let devices: DevicesStore
    let deviceLog: DeviceLogStore
    let deviceFiles: DeviceFilesStore
    let projects: ProjectsStore
    let images = ImageToolsStore()
    let env = EnvStore()
    let webhooks = WebhookStore()
    let sites: SiteStore
    let awake = AwakeStore()
    let tunnels = TunnelStore()
    let services = ServicesStore()
    let identity: IdentityStore
    let flutter = FlutterReleaseStore()
    let flutterCode = FlutterCodeStore()
    let flutterRun: FlutterRunStore
    let appShare: AppShareStore

    init(settings: SettingsStore, notifications: NotificationService, screenshotFolder: @escaping () -> String) {
        devices = DevicesStore(screenshotFolder: screenshotFolder)
        flutterRun = FlutterRunStore(devices: devices)
        appShare = AppShareStore(tunnels: tunnels)
        deviceLog = DeviceLogStore(service: devices.service)
        deviceFiles = DeviceFilesStore(service: devices.service)
        projects = ProjectsStore(settings: settings)
        sites = SiteStore(notifications: notifications)
        identity = IdentityStore(settings: settings)
    }
}
