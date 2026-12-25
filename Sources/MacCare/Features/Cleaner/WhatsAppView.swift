// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

struct WhatsAppView: View {
    @Environment(WhatsAppStore.self) private var store
    @State private var isConfirming = false

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .toolbar {
                if store.phase != .idle {
                    Button("Scan Again", systemImage: "arrow.clockwise") { Task { await store.scan() } }.disabled(store.isBusy)
                }
            }
            .task { await store.watchWhatsApp() }
            .alert("Move ^[\(store.selectedCount) file](inflect: true) to the Trash?", isPresented: $isConfirming) {
                Button("Move to Trash", role: .destructive) { Task { await store.removeSelected() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("\(Format.disk(store.selectedSize)) in total. Your messages stay, but these files no longer open in WhatsApp on this Mac, and WhatsApp cannot always download them again. Empty the Trash to free the space.")
            }
            .cleanupReport(Bindable(store).report)
    }

    @ViewBuilder
    private var content: some View {
        switch store.phase {
        case .idle:
            message("See what WhatsApp keeps on this Mac", "message", "Shows the size of photos, videos, voice messages and documents. MacCare does not open them and does not read your messages.") {
                Button("Scan") { Task { await store.scan() } }.buttonStyle(.borderedProminent).controlSize(.large)
            }
        case .scanning:
            ProgressView("Looking through WhatsApp…")
        case .notInstalled:
            message("WhatsApp is not used on this Mac", "message", "There is nothing to clean here.") {}
        case .accessDenied:
            message("macOS protects the WhatsApp folder", "lock", "Turn on MacCare under Full Disk Access, then quit MacCare completely and open it again.") {
                Button("Open Settings") { SystemSettingsLink.fullDiskAccess.open() }.buttonStyle(.borderedProminent)
                Button("Try Again") { Task { await store.scan() } }
            }
        case .unknownLayout:
            message("This WhatsApp version is not supported yet", "questionmark.folder", "It stores its files in a way MacCare does not know, so nothing can be deleted. Please report it on GitHub.") {
                Link("Report", destination: AppInfo.issues)
            }
        case let .failed(text):
            message("Could not read WhatsApp", "exclamationmark.triangle", text) {
                Button("Try Again") { Task { await store.scan() } }
            }
        case .ready, .cleaning:
            results
        }
    }

    private func message(_ title: String, _ symbol: String, _ text: String, @ViewBuilder actions: () -> some View) -> some View {
        ContentUnavailableView { Label(title, systemImage: symbol) } description: { Text(text) } actions: { actions() }
    }

    private var results: some View {
        @Bindable var store = store
        return List {
            if store.isWhatsAppOpen {
                HStack {
                    Label("Quit WhatsApp before cleaning, so it does not use the files.", systemImage: "exclamationmark.circle")
                    Spacer()
                    Button("Quit WhatsApp") { store.quitWhatsApp() }
                }
                .font(.callout)
            }
            Section {
                ForEach(store.groups) { WhatsAppGroupRow(group: $0) }
            } header: {
                Picker("Show", selection: $store.age) {
                    ForEach(WhatsAppStore.Age.allCases) { Text($0.title).tag($0) }
                }
                .fixedSize()
                .padding(.vertical, 4)
            }
        }
        .disabled(store.isBusy)
        .overlay {
            if store.groups.isEmpty { ContentUnavailableView("No WhatsApp files", systemImage: "checkmark.circle") }
        }
        .bottomBar {
            if case let .cleaning(completed, total) = store.phase {
                ProgressView(value: Double(completed), total: Double(max(total, 1))).frame(width: 140)
                Text("Moving \(completed) of \(total)")
            } else {
                Text("\(Format.disk(store.totalSize)) in WhatsApp")
            }
            Spacer()
            Button("Clean \(Format.disk(store.selectedSize))") { isConfirming = true }
                .buttonStyle(.borderedProminent)
                .disabled(store.isBusy || store.isWhatsAppOpen || store.selectedCount == 0)
                .help(store.isWhatsAppOpen ? "Quit WhatsApp first" : "Moves the selected files to the Trash")
        }
    }
}

/// One kind of file, expandable to its largest files.
private struct WhatsAppGroupRow: View {
    private static let shownFiles = 30

    let group: WhatsAppStore.Group
    @Environment(WhatsAppStore.self) private var store
    @State private var isExpanded = false

    var body: some View {
        let rule = WhatsAppCleaner.rule(group.kind)
        DisclosureGroup(isExpanded: $isExpanded) {
            ForEach(group.files.prefix(Self.shownFiles), id: \.path) { WhatsAppFileRow(file: $0) }
            if group.files.count > Self.shownFiles {
                Text("The \(Self.shownFiles) largest of \(group.files.count) files are shown.").font(.caption).foregroundStyle(.secondary)
            }
        } label: {
            HStack(spacing: Spacing.medium) {
                Toggle(isOn: Binding(get: { store.selection.contains(group.kind) }, set: { store.setSelected($0, kind: group.kind) })) { EmptyView() }
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .disabled(group.files.isEmpty)
                    .accessibilityLabel("Select \(rule.name)")
                Image(systemName: group.kind.symbol).foregroundStyle(.secondary).frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(rule.name)
                    Text("^[\(group.files.count) file](inflect: true). All ages together: \(Format.disk(group.totalSize)).")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                CleanupGuideButton(title: rule.name, detail: rule.detail, guide: rule.guide, removal: rule.removal)
                Spacer()
                Text(Format.disk(group.size)).monospacedDigit()
            }
            .padding(.vertical, 3)
        }
    }
}

private struct WhatsAppFileRow: View {
    let file: WhatsAppFile

    var body: some View {
        HStack(spacing: Spacing.medium) {
            Text((file.path as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle)
            Spacer()
            Text(file.date.formatted(date: .abbreviated, time: .omitted)).foregroundStyle(.secondary)
            Button("Show in Finder", systemImage: "magnifyingglass") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: file.path)])
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("Show in Finder")
            Text(Format.disk(file.size)).monospacedDigit().frame(width: 76, alignment: .trailing)
        }
        .font(.callout)
    }
}

private extension WhatsAppMediaKind {
    var symbol: String {
        switch self {
        case .photos: "photo"
        case .videos: "video"
        case .voice: "waveform"
        case .documents: "doc"
        }
    }
}
