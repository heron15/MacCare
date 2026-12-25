// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

struct PortsView: View {
    @Environment(PortsStore.self) private var store
    @State private var search = ""

    var body: some View {
        List {
            Section {
                ForEach(shown) { PortRow(port: $0) }
            } footer: {
                Text("Ports of macOS services that run for all users are not listed.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .overlay {
            if !store.hasLoaded {
                ProgressView()
            } else if shown.isEmpty {
                ContentUnavailableView(search.isEmpty ? "No open ports" : "Nothing found", systemImage: "network")
            }
        }
        .searchable(text: $search, prompt: "Port, project or program")
        .task { await store.watch() }
    }

    private var shown: [ListeningPort] {
        let search = search.trimmingCharacters(in: .whitespaces)
        guard !search.isEmpty else { return store.ports }
        return store.ports.filter { port in
            String(port.port).hasPrefix(search) || [port.programName, port.projectName, port.tool?.displayName]
                .contains { $0?.localizedCaseInsensitiveContains(search) == true }
        }
    }
}

private struct PortRow: View {
    let port: ListeningPort
    @Environment(PortsStore.self) private var store
    @Environment(MonitorStore.self) private var monitor
    @Environment(ProcessActionStore.self) private var actions
    @State private var isShowingCode = false

    private var group: ProcessGroup? { monitor.groups.first { $0.members.contains { $0.pid == port.pid } } }

    var body: some View {
        HStack(spacing: Spacing.medium) {
            Text(String(port.port)).font(.title3.weight(.semibold)).monospacedDigit().frame(width: 64, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(group?.name ?? port.tool?.displayName ?? port.programName).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 0)
            Button("Open", systemImage: "safari") { if let url = URL(string: localAddress) { NSWorkspace.shared.open(url) } }
                .help("Open \(localAddress)")
            Button("Phone", systemImage: "qrcode") { isShowingCode = true }
                .help("Open on a phone in the same network")
                .popover(isPresented: $isShowingCode) { PhoneAccessView(port: port, networkAddress: store.networkAddress) }
            ShareLinkButton(port: port.port)
            if let group { ProcessStopControl(group: group, actions: actions).frame(width: 54) } else { Color.clear.frame(width: 54, height: 1) }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(.vertical, 4)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .contextMenu {
            Button("Copy Address") { Pasteboard.copy(localAddress) }
            Button("Copy Process ID") { Pasteboard.copy(String(port.pid)) }
            if let path = port.projectPath { Button("Show Folder") { NSWorkspace.shared.open(URL(fileURLWithPath: path)) } }
        }
    }

    private var localAddress: String { "http://localhost:\(port.port)" }

    private var detail: String {
        [port.projectName, port.isLocalOnly ? "Only this Mac" : "Open to your network", "PID \(port.pid)"].compactMap(\.self).joined(separator: " · ")
    }
}

/// QR code to open a local server on a phone, or why that does not work.
private struct PhoneAccessView: View {
    let port: ListeningPort
    let networkAddress: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            if port.isLocalOnly {
                Text("Only this Mac can open it").font(.headline)
                Text("Start the server for your network first. For example:").foregroundStyle(.secondary)
                Text("next dev -H 0.0.0.0\nvite --host\nflutter run -d web-server --web-hostname 0.0.0.0")
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
            } else if let networkAddress {
                let address = "http://\(networkAddress):\(port.port)"
                QRCodeView(text: address).frame(width: 200, height: 200).frame(maxWidth: .infinity)
                HStack {
                    Text(address).textSelection(.enabled).lineLimit(1)
                    Spacer()
                    CopyButton(text: address).labelStyle(.iconOnly).buttonStyle(.borderless)
                }
                Text("Scan it with a phone in the same Wi-Fi.").font(.caption).foregroundStyle(.secondary)
            } else {
                Text("No network").font(.headline)
                Text("Connect this Mac to the same Wi-Fi as your phone.").foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(Spacing.medium)
        .frame(width: 300)
    }
}
