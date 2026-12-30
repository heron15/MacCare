// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

enum DevToolID: String, HubItem, CaseIterable {
    case ports, toolbox, devices, projects, services, identity, images, env, webhooks, sites, awake, search

    var id: Self { self }

    var title: String {
        switch self {
        case .ports: "Ports"
        case .toolbox: "Text Toolbox"
        case .devices: "Devices"
        case .projects: "Projects"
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
        case .projects: "All your projects with their Git state. Run one, build it for the stores, and look after the assets and colors of a Flutter app."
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
        case .devices: "ios simulator android emulator adb apk deep link screenshot phone wifi wireless pair"
        case .projects: "git branch repository code terminal flutter release version pubspec apk aab appbundle ipa build sha1 sha256 keystore fingerprint play store asset image icon unused color lottie package pub.dev permission manifest hot reload run share qr download install"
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
    @Environment(FlutterRunStore.self) private var run
    @Environment(AppShareStore.self) private var share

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
        case .projects where share.isSharing: HubBadge(text: "Sharing", status: .warning)
        case .projects where run.isActive: HubBadge(text: "Running", status: .good)
        case .identity where identity.mismatchCount > 0: HubBadge(text: "\(identity.mismatchCount) to check", status: .serious)
        case .webhooks where webhooks.isRunning: HubBadge(text: "Listening", status: .good)
        case .awake where awake.isActive: HubBadge(text: "On", status: .good)
        case .sites where sites.isMonitoring:
            sites.downCount > 0 ? HubBadge(text: "\(sites.downCount) down", status: .critical) : HubBadge(text: "Watching", status: .good)
        default: nil
        }
    }
}
