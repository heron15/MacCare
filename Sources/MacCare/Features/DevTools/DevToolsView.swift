// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

enum DevToolID: String, HubItem, CaseIterable {
    case ports, toolbox, devices, projects, flutter, services, identity, images, env, webhooks, sites, awake, search

    var id: Self { self }

    var title: String {
        switch self {
        case .ports: "Ports"
        case .toolbox: "Text Toolbox"
        case .devices: "Devices"
        case .projects: "Projects"
        case .flutter: "Flutter Release"
        case .services: "Services"
        case .identity: "Identity Guard"
        case .images: "Image Tools"
        case .env: "Env Compare"
        case .webhooks: "Webhook Catcher"
        case .sites: "Site Monitor"
        case .awake: "Keep Awake"
        case .search: "Quick Search"
        }
    }

    var summary: String {
        switch self {
        case .ports: "See which server uses a port, stop it, or open it on your phone with a QR code."
        case .toolbox: "JSON, Dart and TypeScript models, JWT, Base64, time, hashes and regex."
        case .devices: "Start simulators and emulators, install apps, open links and take screenshots."
        case .projects: "All your projects with their Git state. Open one or run its commands."
        case .flutter: "Raise the version, build for the stores and copy the signing fingerprints."
        case .services: "Start and stop databases and other Homebrew services, and Docker containers."
        case .identity: "See which Git email and Firebase project each project uses, so accounts do not mix."
        case .images: "Make pictures smaller, convert them, or create all app icon sizes."
        case .env: "Find variables that are missing in an .env file. Values stay hidden."
        case .webhooks: "Receive requests on this Mac and look at their headers and body."
        case .sites: "Get a message when your site or API is down, or its certificate ends soon."
        case .awake: "Keep your Mac from sleeping during a long build or download."
        case .search: "Open any tool, project or port with one shortcut."
        }
    }

    var symbol: String {
        switch self {
        case .ports: "network"
        case .toolbox: "curlybraces"
        case .devices: "iphone"
        case .projects: "folder"
        case .flutter: "shippingbox"
        case .services: "server.rack"
        case .identity: "person.badge.key"
        case .images: "photo.on.rectangle"
        case .env: "key"
        case .webhooks: "tray.and.arrow.down"
        case .sites: "globe"
        case .awake: "cup.and.saucer"
        case .search: "magnifyingglass"
        }
    }

    var tint: Color {
        switch self {
        case .ports: .blue
        case .toolbox: .purple
        case .devices: .teal
        case .projects: .orange
        case .flutter: .cyan
        case .services: .mint
        case .identity: .red
        case .images: .pink
        case .env: .yellow
        case .webhooks: .indigo
        case .sites: .green
        case .awake: .brown
        case .search: .gray
        }
    }

    /// Other words people search for.
    var keywords: String {
        switch self {
        case .ports: "localhost server kill process qr lan"
        case .toolbox: "json format dart typescript model jwt token base64 url encode timestamp unix hash md5 sha uuid regex"
        case .devices: "ios simulator android emulator adb apk deep link screenshot phone"
        case .projects: "git branch repository code terminal"
        case .flutter: "version pubspec apk aab appbundle ipa build sha1 sha256 keystore fingerprint play store"
        case .services: "postgres redis mysql brew docker container database start stop"
        case .identity: "git email account github firebase gcloud user work personal"
        case .images: "compress resize webp avif png jpeg icon favicon"
        case .env: "environment dotenv variables"
        case .webhooks: "http request stripe callback"
        case .sites: "uptime ssl certificate status down"
        case .awake: "caffeinate sleep caffeine"
        case .search: "spotlight launcher find"
        }
    }
}

struct DevToolsView: View {
    @Environment(AppRouter.self) private var router
    @Environment(WebhookStore.self) private var webhooks
    @Environment(SiteStore.self) private var sites
    @Environment(AwakeStore.self) private var awake
    @Environment(TunnelStore.self) private var tunnels
    @Environment(IdentityStore.self) private var identity

    var body: some View {
        HubView(
            title: AppSection.devTools.title, sections: [HubSection(items: DevToolID.allCases)],
            selection: Bindable(router).devTool, badge: badge
        ) { tool in
            switch tool {
            case .ports: PortsView()
            case .toolbox: ToolboxView()
            case .devices: DevicesView()
            case .projects: ProjectsView()
            case .flutter: FlutterReleaseView()
            case .services: ServicesView()
            case .identity: IdentityView()
            case .images: ImageToolsView()
            case .env: EnvCompareView()
            case .webhooks: WebhooksView()
            case .sites: SitesView()
            case .awake: AwakeView()
            case .search: ToolPage(tool: .quickSearch)
            }
        }
    }

    /// Marks tools that go on in the background.
    private func badge(_ tool: DevToolID) -> HubBadge? {
        switch tool {
        case .ports where tunnels.count > 0: HubBadge(text: "\(tunnels.count) shared", status: .warning)
        case .identity where identity.mismatchCount > 0: HubBadge(text: "\(identity.mismatchCount) to check", status: .serious)
        case .webhooks where webhooks.isRunning: HubBadge(text: "Listening", status: .good)
        case .awake where awake.isActive: HubBadge(text: "On", status: .good)
        case .sites where sites.isMonitoring:
            sites.downCount > 0 ? HubBadge(text: "\(sites.downCount) down", status: .critical) : HubBadge(text: "Watching", status: .good)
        default: nil
        }
    }
}
