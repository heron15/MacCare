// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

struct ServicesView: View {
    @Environment(ServicesStore.self) private var store

    var body: some View {
        List {
            if store.list.hasHomebrew, !store.list.services.isEmpty {
                Section("Homebrew") {
                    ForEach(store.list.services) { service in
                        ServiceRow(
                            id: service.id, name: service.name, detail: service.state.title, isRunning: service.state == .running,
                            status: service.state.status
                        ) { action in Task { await store.perform(action, on: service) } }
                    }
                }
            }
            if store.list.docker != .notInstalled {
                Section("Docker containers") {
                    switch store.list.docker {
                    case .running where store.list.containers.isEmpty:
                        Text("No containers yet.").foregroundStyle(.secondary)
                    case .running:
                        ForEach(store.list.containers) { container in
                            ServiceRow(
                                id: container.id, name: container.name, detail: container.detail, isRunning: container.isRunning,
                                status: container.isRunning ? .good : nil, ports: container.isRunning ? container.ports : []
                            ) { action in Task { await store.perform(action, on: container) } }
                        }
                    default:
                        HStack {
                            Text("Docker is not running.").foregroundStyle(.secondary)
                            Spacer()
                            Button("Open Docker") { Task { await store.openDocker() } }
                        }
                    }
                }
            }
        }
        .overlay {
            if !store.hasLoaded {
                ProgressView("Looking for services…")
            } else if store.list.isEmpty, store.list.docker == .notInstalled {
                ContentUnavailableView(
                    "No services", systemImage: "server.rack",
                    description: Text(store.list.hasHomebrew
                        ? "Programs installed with Homebrew that can run in the background, such as PostgreSQL and Redis, appear here. So do Docker containers."
                        : "Install Homebrew or Docker to start and stop databases and other background programs here.")
                )
            }
        }
        .toolbar { Button("Refresh", systemImage: "arrow.clockwise") { Task { await store.refresh() } } }
        .task { await store.watch() }
    }
}

private struct ServiceRow: View {
    let id: String
    let name: String
    let detail: String
    let isRunning: Bool
    /// Nil shows no mark, for something that is simply off.
    let status: Status?
    var ports: [Int] = []
    let perform: (ServiceAction) -> Void
    @Environment(ServicesStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            HStack(spacing: Spacing.medium) {
                Image(systemName: status?.symbol ?? "circle").foregroundStyle(status?.color ?? .secondary).frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).lineLimit(1).truncationMode(.middle)
                    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: Spacing.small)
                ForEach(ports.prefix(3), id: \.self) { port in
                    Button(":\(String(port))") { if let url = URL(string: "http://localhost:\(port)") { NSWorkspace.shared.open(url) } }
                        .buttonStyle(.link).help("Open http://localhost:\(String(port))")
                }
                if store.busy.contains(id) {
                    ProgressView().controlSize(.small)
                } else if isRunning {
                    Button("Restart") { perform(.restart) }
                    Button("Stop") { perform(.stop) }
                } else {
                    Button("Start") { perform(.start) }
                }
            }
            if let problem = store.problems[id] { ProblemLabel(text: problem) }
        }
        .controlSize(.small)
        .padding(.vertical, 3)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .accessibilityElement(children: .contain)
        .contextMenu { Button("Copy Name") { Pasteboard.copy(name) } }
    }
}

private extension BackgroundService.State {
    var title: String {
        switch self {
        case .running: "Running"
        case .stopped: "Not running"
        case .failed: "Ended with an error"
        }
    }

    var status: Status? {
        switch self {
        case .running: .good
        case .stopped: nil
        case .failed: .critical
        }
    }
}

private extension DockerContainer {
    var detail: String { [project, image, status].compactMap(\.self).joined(separator: " · ") }
}
