// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

struct AppUninstallView: View {
    @Environment(AppUninstallStore.self) private var store
    @State private var search = ""

    var body: some View {
        @Bindable var store = store
        List(shown) { AppRow(app: $0) }
            .overlay {
                if !store.hasLoaded {
                    ProgressView("Looking for apps…")
                } else if shown.isEmpty {
                    ContentUnavailableView(search.isEmpty ? "No apps to remove" : "Nothing found", systemImage: "app.dashed")
                }
            }
            .searchable(text: $search, prompt: "App")
            .toolbar {
                Picker("Order", selection: $store.order) {
                    ForEach(AppUninstallStore.Order.allCases) { Text($0.title).tag($0) }
                }
                .help("Order of the list")
            }
            .sheet(item: $store.candidate) { _ in UninstallSheet() }
            .cleanupReport($store.report)
            .task { await store.load() }
    }

    private var shown: [InstalledApp] {
        let search = search.trimmingCharacters(in: .whitespaces)
        return search.isEmpty ? store.sorted : store.sorted.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }
}

private struct AppRow: View {
    let app: InstalledApp
    @Environment(AppUninstallStore.self) private var store

    var body: some View {
        HStack(spacing: Spacing.medium) {
            AppIcon(path: app.path).frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: Spacing.small)
            if let size = store.sizes[app.id] {
                Text(Format.disk(size)).monospacedDigit().foregroundStyle(.secondary)
            } else {
                ProgressView().controlSize(.small)
            }
            Button("Uninstall…") { store.choose(app) }.controlSize(.small)
        }
        .padding(.vertical, 3)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .contextMenu {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: app.path)]) }
            Button("Copy Bundle ID") { Pasteboard.copy(app.bundleID) }
        }
    }

    private var detail: String {
        let used = store.lastUsed[app.id].map { "Last opened \($0.formatted(.relative(presentation: .named)))" }
        return [app.version.map { "Version \($0)" }, used].compactMap(\.self).joined(separator: " · ")
    }
}

/// The app's own icon. macOS keeps icons ready, so this costs little.
private struct AppIcon: View {
    let path: String

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().accessibilityHidden(true)
    }
}

/// Shows what goes to the Trash with the app, and asks before anything is moved.
private struct UninstallSheet: View {
    @Environment(AppUninstallStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let candidate = store.candidate {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                HStack(spacing: Spacing.medium) {
                    AppIcon(path: candidate.app.path).frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Uninstall \(candidate.app.name)?").font(.title3.weight(.semibold))
                        Text("The app and the files you leave selected are moved to the Trash, so you can put them back.").foregroundStyle(.secondary)
                    }
                }
                List {
                    row(title: candidate.app.path.lastPathComponent, detail: Format.homeRelative(candidate.app.path), size: store.sizes[candidate.app.id]) {
                        Toggle(isOn: .constant(true)) { EmptyView() }.disabled(true)
                    }
                    ForEach(candidate.leftovers.filter { $0.isCertain && !$0.needsAdministrator }) { row($0, in: candidate) }
                    section("Check these yourself", "They look like files of this app, but another app or a command line tool may use them too.", candidate.leftovers.filter { !$0.isCertain && !$0.needsAdministrator }) {
                        row($0, in: candidate)
                    }
                    section("Need an administrator", "Show these in Finder first and move them to the Trash there.", candidate.leftovers.filter(\.needsAdministrator)) { leftover in
                        row(title: leftover.path.lastPathComponent, detail: leftover.path, size: leftover.size) { FinderButton(file: URL(fileURLWithPath: leftover.path)) }
                    }
                    if candidate.isLoading {
                        HStack {
                            ProgressView().controlSize(.small)
                            Text("Looking for its files…").foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(minHeight: 300)
                .clipShape(.rect(cornerRadius: 8))
                if candidate.isRunning {
                    HStack {
                        Label("\(candidate.app.name) is open. Quit it first.", systemImage: "exclamationmark.circle")
                        Spacer()
                        Button("Quit \(candidate.app.name)", action: store.quitCandidate)
                    }
                    .font(.callout)
                }
                HStack {
                    Text("\(Format.disk(store.selectedSize)) in total").monospacedDigit().foregroundStyle(.secondary)
                    Spacer()
                    if store.isRemoving { ProgressView().controlSize(.small) }
                    Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Move to Trash", role: .destructive) { Task { await store.removeCandidate() } }
                        .disabled(candidate.isLoading || candidate.isRunning || store.isRemoving)
                }
            }
            .padding(Spacing.large)
            .frame(width: 560)
            .task { await store.watchCandidate() }
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ explanation: String, _ leftovers: [AppLeftover], @ViewBuilder row: @escaping (AppLeftover) -> some View) -> some View {
        if !leftovers.isEmpty {
            Section {
                ForEach(leftovers) { row($0) }
            } header: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                    Text(explanation).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func row(_ leftover: AppLeftover, in candidate: AppUninstallStore.Candidate) -> some View {
        row(title: leftover.path.lastPathComponent, detail: Format.homeRelative(leftover.path), size: leftover.size) {
            Toggle(isOn: Binding(get: { candidate.selection.contains(leftover.id) }, set: { store.setSelected($0, leftover: leftover) })) { EmptyView() }
        }
    }

    private func row(title: String, detail: String, size: Int64?, @ViewBuilder toggle: () -> some View) -> some View {
        HStack(spacing: Spacing.medium) {
            toggle().toggleStyle(.checkbox).labelsHidden().accessibilityLabel("Remove \(title)")
            VStack(alignment: .leading, spacing: 2) {
                Text(title).lineLimit(1).truncationMode(.middle)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: Spacing.small)
            if let size { Text(Format.disk(size)).monospacedDigit().foregroundStyle(.secondary) }
        }
    }
}

private extension String {
    var lastPathComponent: String { (self as NSString).lastPathComponent }
}
