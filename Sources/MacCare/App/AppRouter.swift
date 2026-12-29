// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import Observation

/// Pages in the sidebar.
enum AppSection: Hashable, Identifiable {
    case overview, processes, cleaner, converter, rename, devTools, about
    case tool(ToolID)

    static let care: [AppSection] = [.overview, .processes, .cleaner]
    static let tools: [AppSection] = ToolID.sidebar.map(AppSection.tool) + [.devTools, .converter, .rename]

    /// In the order of the sidebar.
    static let all: [AppSection] = care + tools + [.about]

    var id: Self { self }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .processes: "Processes"
        case .cleaner: "Cleaner"
        case .converter: "Converter"
        case .rename: "Rename Files"
        case .devTools: "Dev Tools"
        case .about: "About"
        case let .tool(tool): tool.title
        }
    }

    var symbol: String {
        switch self {
        case .overview: "gauge.with.dots.needle.33percent"
        case .processes: "list.bullet.rectangle"
        case .cleaner: "sparkles"
        case .converter: "arrow.triangle.2.circlepath"
        case .rename: "character.cursor.ibeam"
        case .devTools: "hammer"
        case .about: "info.circle"
        case let .tool(tool): tool.symbol
        }
    }
}

/// Everything the app can open: a sidebar page, or a page inside Cleaner, Converter or Dev Tools.
enum AppDestination: Hashable {
    case section(AppSection)
    case cleaner(CleanerID)
    case converter(ConverterID)
    case devTool(DevToolID)

    var title: String {
        switch self {
        case let .section(section): section.title
        case let .cleaner(page): page.title
        case let .converter(page): page.title
        case let .devTool(tool): tool.title
        }
    }
}

@MainActor
@Observable
final class AppRouter {
    var section: AppSection = .overview
    /// The open page inside Cleaner, Converter and Dev Tools. Nil shows all of them.
    var cleanerPage: CleanerID?
    var converterPage: ConverterID?
    var devTool: DevToolID?

    /// Whether the current section shows one of its inner pages instead of its first page.
    var isInnerPageOpen: Bool {
        switch section {
        case .cleaner: cleanerPage != nil
        case .converter: converterPage != nil
        case .devTools: devTool != nil
        case .overview, .processes, .rename, .about, .tool: false
        }
    }

    /// A click in the sidebar. Another section opens where it was left; the section that is already open goes back
    /// to its first page, as in the App Store and other Mac apps.
    func select(_ section: AppSection) {
        guard section == self.section else {
            self.section = section
            return
        }
        switch section {
        case .cleaner: cleanerPage = nil
        case .converter: converterPage = nil
        case .devTools: devTool = nil
        case .overview, .processes, .rename, .about, .tool: break
        }
    }

    func open(_ destination: AppDestination) {
        switch destination {
        case let .section(section):
            self.section = section
        case let .cleaner(page):
            section = .cleaner
            cleanerPage = page
        case let .converter(page):
            section = .converter
            converterPage = page
        case let .devTool(tool):
            section = .devTools
            devTool = tool
        }
    }
}
