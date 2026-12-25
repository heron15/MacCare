// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import SwiftUI

/// Button that opens the public link of a port. Shows at a glance when the port is shared.
struct ShareLinkButton: View {
    let port: Int
    @Environment(TunnelStore.self) private var tunnels
    @State private var isShowing = false

    var body: some View {
        let isShared = tunnels.links[port] != nil
        Button(isShared ? "Shared on the Internet" : "Share on the Internet", systemImage: isShared ? "globe.badge.chevron.backward" : "globe") { isShowing = true }
            .foregroundStyle(isShared ? AnyShapeStyle(.orange) : AnyShapeStyle(.tint))
            .help(isShared ? "Anyone with the link can open this server" : "Create a link that opens this server from anywhere")
            .popover(isPresented: $isShowing) { ShareLinkView(port: port) }
    }
}

/// Creates, shows and stops the public link of one port.
struct ShareLinkView: View {
    let port: Int
    @Environment(TunnelStore.self) private var tunnels

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            switch tunnels.links[port] {
            case .starting?:
                HStack(spacing: Spacing.small) {
                    ProgressView().controlSize(.small)
                    Text("Creating the link…")
                    Spacer()
                    Button("Cancel") { tunnels.stop(port: port) }
                }
            case let .ready(address)?:
                shared(address.absoluteString)
            case nil:
                offer
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(Spacing.medium)
        .frame(width: 320)
    }

    @ViewBuilder
    private var offer: some View {
        Text("Share port \(String(port)) on the internet").font(.headline)
        if tunnels.isInstalled {
            Text("Creates a link that anyone who has it can open, until you stop it or quit MacCare. The traffic goes through Cloudflare.")
                .foregroundStyle(.secondary)
            if let problem = tunnels.problems[port] { ProblemLabel(text: problem) }
            Button("Create Link") { tunnels.start(port: port) }.buttonStyle(.borderedProminent)
        } else {
            Text("This needs Cloudflare's free tool cloudflared. Install it in Terminal:").foregroundStyle(.secondary)
            HStack {
                Text(Self.installCommand).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                Spacer()
                CopyButton(text: Self.installCommand).labelStyle(.iconOnly).buttonStyle(.borderless)
            }
        }
    }

    @ViewBuilder
    private func shared(_ address: String) -> some View {
        QRCodeView(text: address).frame(width: 180, height: 180).frame(maxWidth: .infinity)
        HStack {
            Text(address).textSelection(.enabled).lineLimit(1).truncationMode(.middle)
            Spacer()
            CopyButton(text: address).labelStyle(.iconOnly).buttonStyle(.borderless)
        }
        Label("Anyone with this link can open port \(String(port)) of this Mac.", systemImage: "exclamationmark.circle")
            .font(.caption).foregroundStyle(.secondary)
        HStack {
            Button("Open") { if let url = URL(string: address) { NSWorkspace.shared.open(url) } }
            Spacer()
            Button("Stop Sharing", role: .destructive) { tunnels.stop(port: port) }
        }
    }

    private static let installCommand = "brew install cloudflared"
}
