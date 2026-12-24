// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

struct ProcessesView: View {
    @Environment(MonitorStore.self) private var monitor
    @Environment(ProcessActionStore.self) private var actions

    @State private var selection: ProcessGroup.ID?
    @State private var list = ProcessList()
    @State private var filter = ProcessFilter()
    @State private var sortOrder = [KeyPathComparator(\ProcessGroup.cpuPercent, order: .reverse)]

    var body: some View {
        VStack(spacing: 0) {
            ProcessFilterBar(filter: $filter, count: list.rows.count)
            Divider()
            table
        }
        .navigationTitle(AppSection.processes.title)
        .searchable(text: $filter.searchText, prompt: "Name, project or port")
        .toolbar {
            Button("Sort Again", systemImage: "arrow.up.arrow.down", action: sort)
                .help("Rows stay in place while the numbers change. Sort them again by the current numbers.")
            Button("Login Items", systemImage: "power") { SystemSettingsLink.loginItems.open() }
                .help("Choose what starts with your Mac in System Settings")
        }
        .inspector(isPresented: .constant(true)) {
            ProcessInspectorView(group: monitor.groups.first { $0.id == selection })
                .inspectorColumnWidth(min: 220, ideal: 250, max: 340)
        }
        .onAppear(perform: sort)
        .onChange(of: filter, sort)
        .onChange(of: sortOrder, sort)
        .onChange(of: monitor.groups) { list.update(monitor.groups, filter: filter, by: sortOrder) }
    }

    private var table: some View {
        Table(list.rows, selection: $selection, sortOrder: $sortOrder) {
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
            if let error = monitor.errorMessage, list.rows.isEmpty {
                ContentUnavailableView("No process data", systemImage: "exclamationmark.triangle", description: Text(error))
            } else if list.rows.isEmpty, !monitor.groups.isEmpty {
                nothingFound
            }
        }
    }

    private var nothingFound: some View {
        ContentUnavailableView {
            Label("Nothing found", systemImage: "magnifyingglass")
        } description: {
            Text(filter.access == .quittable ? "No process you can quit matches. Locked ones are hidden." : "Try another filter or search.")
        } actions: {
            if filter.access == .quittable { Button("Show Everything") { filter.access = .all } }
        }
    }

    private func sort() { list.sort(monitor.groups, filter: filter, by: sortOrder) }
}
