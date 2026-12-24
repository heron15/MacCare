// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

struct ProcessInspectorView: View {
    let group: ProcessGroup?
    @Environment(ProcessActionStore.self) private var actions

    var body: some View {
        if let group {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    header(group)
                    Text(group.explanation).font(.callout).fixedSize(horizontal: false, vertical: true)
                    controls(group)
                    Divider()
                    facts(group)
                    if group.members.count > 1 { members(group) }
                }
                .padding(Spacing.medium)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            ContentUnavailableView("Select a process", systemImage: "cursorarrow.click", description: Text("See what it does and stop it if you do not need it."))
        }
    }

    private func header(_ group: ProcessGroup) -> some View {
        HStack(spacing: Spacing.small) {
            ProcessIcon(group: group, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name).font(.headline).lineLimit(2)
                Text(group.kind.title).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func controls(_ group: ProcessGroup) -> some View {
        if let reason = group.protection.reason {
            Label(reason, systemImage: "lock.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            HStack {
                Button("Quit") { actions.request(.quit, for: group) }
                if group.canForceQuit {
                    Button("Force Quit", role: .destructive) { actions.request(.force, for: group) }
                }
            }
            .disabled(actions.stopping.contains(group.id))
            .allowsWindowActivationEvents(true)
            if actions.stopping.contains(group.id) {
                Label { Text("Stopping…") } icon: { ProgressView().controlSize(.small) }
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func facts(_ group: ProcessGroup) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            fact("CPU", Format.cpu(group.cpuPercent) + " of one core")
            fact("Memory", Format.memory(group.memory))
            if !group.ports.isEmpty { fact("Ports", group.ports.map(String.init).joined(separator: ", ")) }
            if let project = group.projectPath { fact("Project", Format.homeRelative(project)) }
            fact("Process ID", String(group.root.pid))
            fact("Location", Format.homeRelative(group.bundlePath ?? group.root.path))
            if group.root.path.hasPrefix("/") {
                Button("Show in Finder") {
                    let url = URL(fileURLWithPath: group.bundlePath ?? group.root.path)
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
                .buttonStyle(.link)
                .font(.caption)
            }
        }
    }

    private func fact(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.callout).monospacedDigit().textSelection(.enabled)
        }
    }

    private func members(_ group: ProcessGroup) -> some View {
        DisclosureGroup("\(group.members.count) processes") {
            VStack(spacing: 4) {
                ForEach(group.members) { member in
                    HStack {
                        Text(member.name).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Text(Format.cpu(member.cpuPercent)).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .help("Process ID \(String(member.pid))")
                }
            }
            .font(.caption)
            .padding(.top, 4)
        }
        .font(.callout)
    }
}
