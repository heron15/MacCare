// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import SwiftUI

struct RootView: View {
    @Environment(AppRouter.self) private var router
    @Environment(MonitorStore.self) private var monitor

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 240)
        } detail: {
            switch router.section {
            case .overview: OverviewView()
            case .processes: ProcessesView()
            case .cleaner: CleanerView()
            case .converter: ConverterView()
            case .rename: RenameView()
            case .devTools: DevToolsView()
            case .about: AboutView()
            case let .tool(tool): ToolPage(tool: tool)
            }
        }
        .frame(minWidth: 820, minHeight: 520)
        .processActionPrompts()
        .onAppear {
            BackgroundMode.leave()
            monitor.viewerAppeared()
        }
        .onDisappear { monitor.viewerDisappeared() }
    }
}
