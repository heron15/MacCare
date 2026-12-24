// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import Observation

enum AppSection: Hashable, Identifiable {
    case overview, processes, storage, docker, about
    case tool(ToolID)

    static let care: [AppSection] = [.overview, .processes, .storage, .docker]
    static let tools: [AppSection] = ToolID.allCases.map(AppSection.tool)

    var id: Self { self }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .processes: "Processes"
        case .storage: "Storage"
        case .docker: "Docker"
        case .about: "About"
        case let .tool(tool): tool.title
        }
    }

    var symbol: String {
        switch self {
        case .overview: "gauge.with.dots.needle.33percent"
        case .processes: "list.bullet.rectangle"
        case .storage: "internaldrive"
        case .docker: "shippingbox"
        case .about: "info.circle"
        case let .tool(tool): tool.symbol
        }
    }
}

@MainActor
@Observable
final class AppRouter {
    var section: AppSection = .overview
}
