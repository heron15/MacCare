// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

enum CleanerID: HubItem {
    case storage, docker, whatsApp
    case projects(ProjectKind)

    static let general: [CleanerID] = [.storage, .docker, .whatsApp]
    static let projects = ProjectKind.withBuildFolders.map(CleanerID.projects)

    var id: Self { self }

    var title: String {
        switch self {
        case .storage: "Storage"
        case .docker: "Docker"
        case .whatsApp: "WhatsApp"
        case let .projects(kind): kind.title
        }
    }

    var summary: String {
        switch self {
        case .storage: "Caches, build output, node_modules, logs and the Trash."
        case .docker: "Build cache and images that no container uses."
        case .whatsApp: "Old photos, videos, voice messages and documents from your chats."
        case let .projects(kind): "Build folders and packages of your \(kind.title) projects."
        }
    }

    var symbol: String {
        switch self {
        case .storage: "internaldrive"
        case .docker: "shippingbox"
        case .whatsApp: "message"
        case let .projects(kind): kind.symbol
        }
    }

    var tint: Color {
        switch self {
        case .storage: .indigo
        case .docker: .blue
        case .whatsApp: .green
        case let .projects(kind): kind.tint
        }
    }
}

struct CleanerView: View {
    @Environment(AppRouter.self) private var router
    @Environment(CleanupStore.self) private var cleanup
    @Environment(WhatsAppStore.self) private var whatsApp
    @Environment(ProjectBuildStore.self) private var builds

    var body: some View {
        HubView(
            title: AppSection.cleaner.title,
            sections: [HubSection(title: "General", items: CleanerID.general), HubSection(title: "Project builds", items: CleanerID.projects)],
            selection: Bindable(router).cleanerPage, badge: badge
        ) { page in
            switch page {
            case .storage: StorageView()
            case .docker: DockerView()
            case .whatsApp: WhatsAppView()
            case let .projects(kind): ProjectBuildsView(kind: kind)
            }
        }
    }

    /// Only sizes that are already known. Opening this page starts no scan.
    private func badge(_ page: CleanerID) -> HubBadge? {
        let size = switch page {
        case .storage: cleanup.phase == .ready ? cleanup.totalSize : 0
        case .docker: Int64(0)
        case .whatsApp: whatsApp.totalSize
        case let .projects(kind): builds.builds(of: kind).totalSize
        }
        return size > 0 ? HubBadge(text: "\(Format.disk(size)) found", status: .good) : nil
    }
}
