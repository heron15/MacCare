// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

struct LargeFilesView: View {
    @Environment(LargeFilesStore.self) private var store
    @State private var isConfirming = false

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .toolbar {
                if store.phase != .idle {
                    Button("Other Folder…", systemImage: "folder") { store.chooseFolder() }.disabled(store.isBusy)
                    Button("Scan Again", systemImage: "arrow.clockwise") { store.scan() }.disabled(store.isBusy)
                }
            }
            .alert("Move ^[\(store.selectedFiles.count) file](inflect: true) to the Trash?", isPresented: $isConfirming) {
                Button("Move to Trash", role: .destructive) { Task { await store.removeSelected() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("\(Format.disk(store.selectedSize)) in total. You can put them back from the Trash until you empty it.")
            }
            .cleanupReport(Bindable(store).report)
            .onDisappear(perform: store.stopScan)
    }

    @ViewBuilder
    private var content: some View {
        @Bindable var store = store
        switch store.phase {
        case .idle:
            ContentUnavailableView {
                Label("Find the files that take the most space", systemImage: "doc.viewfinder")
            } description: {
                Text("Looks through your home folder for large files, such as old downloads, videos and disk images. Files of apps, in the Library and inside projects' packages are left out.")
            } actions: {
                Picker("At least", selection: $store.options.minimumSize) {
                    ForEach([50, 100, 500, 1000], id: \.self) { Text(Format.disk(Int64($0) * 1_000_000)).tag($0) }
                }
                .fixedSize()
                Button("Scan Home Folder") { store.scan(NSHomeDirectory()) }.buttonStyle(.borderedProminent).controlSize(.large)
                Button("Choose a Folder…") { store.chooseFolder() }
            }
        case .scanning:
            VStack(spacing: Spacing.medium) {
                ProgressView("Looking through \(Format.homeRelative(store.folder))…")
                Button("Stop", action: store.stopScan)
            }
        case let .failed(text):
            ContentUnavailableView {
                Label("Could not search this folder", systemImage: "exclamationmark.triangle")
            } description: {
                Text(text)
            } actions: {
                Button("Choose a Folder…") { store.chooseFolder() }
            }
        case .ready, .cleaning:
            results
        }
    }

    private var results: some View {
        @Bindable var store = store
        return List {
            Section {
                ForEach(store.files) { LargeFileRow(file: $0) }
            } header: {
                HStack {
                    Picker("Show", selection: $store.age) {
                        ForEach(LargeFilesStore.Age.allCases) { Text($0.title).tag($0) }
                    }
                    .fixedSize()
                    Spacer()
                    Text("\(Format.homeRelative(store.folder)), from \(Format.disk(Int64(store.options.minimumSize) * 1_000_000))").lineLimit(1).truncationMode(.middle)
                }
                .padding(.vertical, 4)
            }
        }
        .disabled(store.isBusy)
        .overlay {
            if store.files.isEmpty { ContentUnavailableView("No large files", systemImage: "checkmark.circle") }
        }
        .bottomBar {
            if case let .cleaning(completed, total) = store.phase {
                ProgressView(value: Double(completed), total: Double(max(total, 1))).frame(width: 140)
                Text("Moving \(completed) of \(total)")
            } else {
                Text("^[\(store.files.count) file](inflect: true), \(Format.disk(store.totalSize)) found")
            }
            Spacer()
            Button("Move \(Format.disk(store.selectedSize)) to Trash") { isConfirming = true }
                .buttonStyle(.borderedProminent)
                .disabled(store.isBusy || store.selection.isEmpty)
        }
    }
}

private struct LargeFileRow: View {
    let file: LargeFile
    @Environment(LargeFilesStore.self) private var store

    var body: some View {
        let url = URL(fileURLWithPath: file.path)
        HStack(spacing: Spacing.medium) {
            Toggle(isOn: Binding(get: { store.selection.contains(file.id) }, set: { store.setSelected($0, file: file) })) { EmptyView() }
                .toggleStyle(.checkbox)
                .labelsHidden()
                .accessibilityLabel("Select \(url.lastPathComponent)")
            VStack(alignment: .leading, spacing: 2) {
                Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Text(Format.homeRelative(url.deletingLastPathComponent().path)).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
            }
            Spacer(minLength: Spacing.small)
            Text(file.date.formatted(date: .abbreviated, time: .omitted)).font(.callout).foregroundStyle(.secondary)
            FinderButton(file: url)
            Text(Format.disk(file.size)).monospacedDigit().frame(width: 80, alignment: .trailing)
        }
        .padding(.vertical, 2)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .contextMenu {
            Button("Open") { NSWorkspace.shared.open(url) }
            Button("Copy Path") { Pasteboard.copy(file.path) }
        }
    }
}
