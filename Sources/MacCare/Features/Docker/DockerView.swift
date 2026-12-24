// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

struct DockerView: View {
    @Environment(DockerStore.self) private var docker
    @State private var isConfirming = false

    var body: some View {
        Group {
            switch docker.phase {
            case .checking: ProgressView("Checking Docker…")
            case .starting: ProgressView("Starting Docker. This can take a minute…")
            case .notInstalled: notInstalled
            case .stopped: stopped
            case let .failed(message): failed(message)
            case .ready, .cleaning: contents
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(AppSection.docker.title)
        .toolbar {
            Button("Scan Again", systemImage: "arrow.clockwise") { Task { await docker.scan() } }
                .disabled([.checking, .starting, .cleaning].contains(docker.phase))
        }
        .task { await docker.scan() }
        .alert("Clean \(Format.disk(docker.selectedSize)) from Docker?", isPresented: $isConfirming) {
            Button("Clean", role: .destructive) { Task { await docker.removeSelected() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This is permanent. Containers and volumes, including your databases, are not touched.")
        }
        .cleanupReport(Bindable(docker).report)
    }

    // MARK: - States

    private var notInstalled: some View {
        ContentUnavailableView(
            "Docker is not installed", systemImage: "shippingbox", description: Text("There is nothing to clean here.")
        )
    }

    private var stopped: some View {
        ContentUnavailableView {
            Label("Docker is not running", systemImage: "shippingbox")
        } description: {
            Text("Docker can only show and clean its data while it is open.")
        } actions: {
            Button("Open Docker and Scan") { Task { await docker.openAndScan() } }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
    }

    private func failed(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Could not read Docker", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Scan Again") { Task { await docker.scan() } }
        }
    }

    // MARK: - Contents

    private var contents: some View {
        List {
            Section("Can be cleaned") {
                if docker.contents.junk.isEmpty {
                    Label("Nothing to clean", systemImage: "checkmark.circle").foregroundStyle(.secondary)
                }
                ForEach(docker.contents.junk) { DockerJunkRow(item: $0) }
            }
            Section("All Docker storage") {
                ForEach(docker.contents.usage) { DockerUsageRow(usage: $0) }
            }
        }
        .disabled(docker.phase == .cleaning)
        .bottomBar {
            if docker.phase == .cleaning {
                ProgressView().controlSize(.small)
                Text("Cleaning. A large cache can take a few minutes.")
            } else {
                Text("\(Format.disk(docker.contents.junk.reduce(0) { $0 + $1.size })) can be cleaned")
            }
            Spacer()
            Button("Clean \(Format.disk(docker.selectedSize))") { isConfirming = true }
                .buttonStyle(.borderedProminent)
                .disabled(docker.phase == .cleaning || docker.selectedItems.isEmpty)
        }
    }
}
