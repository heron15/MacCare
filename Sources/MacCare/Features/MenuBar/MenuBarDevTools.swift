// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

/// Local servers with a button to stop them. Takes no space while none is running.
struct MenuBarPorts: View {
    let onShowAll: () -> Void
    @Environment(PortsStore.self) private var store
    @Environment(MonitorStore.self) private var monitor
    @Environment(ProcessActionStore.self) private var actions
    /// Asked in the row itself, because the usual question belongs to the main window, which may be closed.
    @State private var asking: Question?

    private static let limit = 5

    private struct Question {
        let port: ListeningPort.ID
        let request: TerminationRequest
    }

    var body: some View {
        // Kotlin and other helpers of a build count as Gradle only once they are grouped.
        let servers = store.ports.filter { $0.isLocalServer && group(of: $0)?.tool != .gradle }
        VStack(alignment: .leading, spacing: Spacing.small) {
            if !servers.isEmpty || actions.message != nil {
                Divider()
                MenuBarSectionTitle(title: "Ports", onShowAll: onShowAll)
            }
            ForEach(servers.prefix(Self.limit)) { row($0) }
            if servers.count > Self.limit {
                Button("\(servers.count - Self.limit) more…", action: onShowAll).buttonStyle(.link).font(.caption)
            }
            if let message = actions.message {
                ProblemLabel(text: "\(message.title). \(message.detail)")
                Button("OK") { actions.message = nil }.controlSize(.small)
            }
        }
        .task { await store.watch() }
        .onDisappear { asking = nil }
    }

    private func group(of port: ListeningPort) -> ProcessGroup? {
        monitor.groups.first { $0.members.contains { $0.pid == port.pid } }
    }

    @ViewBuilder
    private func row(_ port: ListeningPort) -> some View {
        let group = group(of: port)
        let name = group?.name ?? port.tool?.displayName ?? port.programName
        HStack(spacing: Spacing.small) {
            Text(String(port.port)).fontWeight(.semibold).monospacedDigit().frame(width: 44, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                Text(name).lineLimit(1)
                if let project = port.projectName, project != name {
                    Text(project).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer(minLength: 0)
            Button("Open port \(String(port.port))", systemImage: "safari") {
                if let url = URL(string: "http://localhost:\(port.port)") { NSWorkspace.shared.open(url) }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("Open in the browser")
            if let group, actions.stopping.contains(group.id) {
                ProgressView().controlSize(.small)
            } else {
                Button("Stop") {
                    if let group { asking = Question(port: port.id, request: TerminationRequest(group: group, mode: .quit)) }
                }
                .controlSize(.small)
                .disabled(group == nil || group?.protection.isProtected == true)
                .accessibilityLabel("Stop port \(String(port.port))")
            }
        }
        if let asking, asking.port == port.id { confirmation(asking.request) }
    }

    private func confirmation(_ request: TerminationRequest) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("Quit \(request.group.name)?").fontWeight(.semibold)
            Text(request.group.explanation).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { asking = nil }
                Button("Quit", role: .destructive) {
                    asking = nil
                    Task {
                        await actions.confirm(request)
                        await store.refresh()
                    }
                }
            }
            .controlSize(.small)
        }
        .padding(Spacing.small)
        .background(.quaternary, in: .rect(cornerRadius: 8))
    }
}

/// Running simulators and emulators, and a menu to start another one. Takes no space without any.
struct MenuBarDevices: View {
    let onShowAll: () -> Void
    @Environment(DevicesStore.self) private var store

    var body: some View {
        let devices = store.list.devices.filter(\.canStartAndStop)
        let stopped = devices.filter { $0.state == .off && !store.busy.contains($0.id) }
        VStack(alignment: .leading, spacing: Spacing.small) {
            if !devices.isEmpty {
                Divider()
                MenuBarSectionTitle(title: "Simulators", onShowAll: onShowAll)
                ForEach(devices.filter { $0.state != .off || store.busy.contains($0.id) || store.problems[$0.id] != nil }) { row($0) }
                if !stopped.isEmpty {
                    Menu("Start a Simulator") {
                        ForEach(stopped) { device in
                            Button("\(device.name) (\(device.detail))") { Task { await store.start(device) } }
                        }
                    }
                    .controlSize(.small)
                    .fixedSize()
                }
            }
        }
        .task { await store.watch() }
    }

    @ViewBuilder
    private func row(_ device: Device) -> some View {
        HStack(spacing: Spacing.small) {
            Image(systemName: device.symbol).foregroundStyle(.secondary).frame(width: 20)
            VStack(alignment: .leading, spacing: 0) {
                Text(device.name).lineLimit(1)
                Text(device.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if store.busy.contains(device.id) || device.state == .starting {
                ProgressView().controlSize(.small)
            } else if device.state != .off {
                Button("Stop") { Task { await store.stop(device) } }
                    .controlSize(.small)
                    .accessibilityLabel("Stop \(device.name)")
            }
        }
        if let problem = store.problems[device.id] { ProblemLabel(text: problem) }
    }
}

private struct MenuBarSectionTitle: View {
    let title: String
    let onShowAll: () -> Void

    var body: some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Button("Show All", action: onShowAll).buttonStyle(.link)
        }
        .font(.caption)
    }
}
