import MacCareCore
import SwiftUI

struct ProcessesView: View {
    @Environment(MonitorStore.self) private var monitor
    @Environment(AppRouter.self) private var router
    @Environment(ProcessActionStore.self) private var actions

    @State private var filter: ProcessKind?
    @State private var searchText = ""
    @State private var sortOrder = [KeyPathComparator(\ProcessGroup.cpuPercent, order: .reverse)]

    var body: some View {
        @Bindable var router = router
        VStack(spacing: 0) {
            filterBar
            Divider()
            table(selection: $router.selectedProcessID)
        }
        .navigationTitle(AppSection.processes.title)
        .searchable(text: $searchText, prompt: "Name, project or port")
        .toolbar {
            Button("Login Items", systemImage: "power") { SystemSettingsLink.loginItems.open() }
                .help("Choose what starts with your Mac in System Settings")
        }
        .inspector(isPresented: .constant(true)) {
            ProcessInspectorView(group: monitor.groups.first { $0.id == router.selectedProcessID })
                .inspectorColumnWidth(min: 220, ideal: 250, max: 340)
        }
        .onAppear(perform: revealSelection)
        .onChange(of: router.selectedProcessID, revealSelection)
    }

    private var filterBar: some View {
        HStack {
            Picker("Show", selection: $filter) {
                Text("All").tag(ProcessKind?.none)
                ForEach(ProcessKind.allCases) { Text($0.title).tag(ProcessKind?.some($0)) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            Spacer()
            Text("^[\(rows.count) item](inflect: true)").font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, Spacing.small)
    }

    private func table(selection: Binding<ProcessGroup.ID?>) -> some View {
        Table(rows, selection: selection, sortOrder: $sortOrder) {
            TableColumn("Name", value: \.name, comparator: .localizedStandard) { group in
                HStack(spacing: Spacing.small) {
                    ProcessIcon(group: group)
                    Text(group.name).lineLimit(1)
                    if let subtitle = group.subtitle {
                        Text(subtitle).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .help(group.explanation)
            }
            TableColumn("CPU", value: \.cpuPercent) { group in
                Text(Format.cpu(group.cpuPercent)).monospacedDigit()
            }
            .width(60)
            TableColumn("Memory", value: \.memory) { group in
                Text(Format.memory(group.memory)).monospacedDigit()
            }
            .width(80)
            TableColumn("") { ProcessStopControl(group: $0, actions: actions) }.width(54)
        }
        .overlay {
            if let error = monitor.errorMessage, rows.isEmpty {
                ContentUnavailableView("No process data", systemImage: "exclamationmark.triangle", description: Text(error))
            } else if rows.isEmpty, !monitor.groups.isEmpty {
                ContentUnavailableView("Nothing found", systemImage: "magnifyingglass", description: Text("Try another filter or search."))
            }
        }
    }

    private var rows: [ProcessGroup] {
        monitor.groups
            .filter { filter == nil || $0.kind == filter }
            .filter(matchesSearch)
            .sorted(using: sortOrder)
    }

    private func matchesSearch(_ group: ProcessGroup) -> Bool {
        guard !searchText.isEmpty else { return true }
        return group.name.localizedCaseInsensitiveContains(searchText)
            || group.projectName?.localizedCaseInsensitiveContains(searchText) == true
            || group.ports.contains { String($0).hasPrefix(searchText) }
    }

    /// Opening a process from another screen must not leave it hidden behind a filter.
    private func revealSelection() {
        guard let id = router.selectedProcessID, !rows.contains(where: { $0.id == id }) else { return }
        filter = nil
        searchText = ""
    }
}
