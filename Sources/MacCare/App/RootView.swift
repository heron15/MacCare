// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import SwiftUI

struct RootView: View {
    @Environment(AppRouter.self) private var router
    @Environment(MonitorStore.self) private var monitor

    var body: some View {
        @Bindable var router = router
        NavigationSplitView {
            List(selection: Binding($router.section)) {
                Section("Mac") { ForEach(AppSection.care, content: row) }
                Section("Tools") { ForEach(AppSection.tools, content: row) }
                Section("MacCare") { row(.about) }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(spacing: Spacing.small) {
                    LogoView(size: 28)
                    Text("MacCare").font(.headline)
                    Spacer()
                }
                .padding(.horizontal, Spacing.medium)
                .padding(.vertical, Spacing.small)
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 180, max: 220)
        } detail: {
            switch router.section {
            case .overview: OverviewView()
            case .processes: ProcessesView()
            case .cleaner: CleanerView()
            case .converter: ConverterView()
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

    private func row(_ section: AppSection) -> some View {
        Label(section.title, systemImage: section.symbol).tag(section)
    }
}

private extension Binding where Value: Sendable {
    /// Lists use an optional selection. Ignoring nil keeps one section always selected.
    init<Wrapped: Sendable>(_ source: Binding<Wrapped>) where Value == Wrapped? {
        self.init(get: { source.wrappedValue }, set: { if let value = $0 { source.wrappedValue = value } })
    }
}
