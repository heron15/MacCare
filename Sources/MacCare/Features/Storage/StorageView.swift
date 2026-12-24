// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

struct StorageView: View {
    @Environment(CleanupStore.self) private var cleanup
    @State private var isConfirming = false

    var body: some View {
        Group {
            if cleanup.phase == .idle { introduction } else { results }
        }
        .navigationTitle(AppSection.storage.title)
        .toolbar {
            if cleanup.phase == .scanning {
                Button("Stop", systemImage: "stop.fill") { cleanup.cancelScan() }
            } else if cleanup.phase != .idle {
                Button("Scan Again", systemImage: "arrow.clockwise") { cleanup.scan() }.disabled(cleanup.isBusy)
            }
        }
        .alert("Clean \(cleanup.selectedItems.count) selected items?", isPresented: $isConfirming) {
            Button("Clean", role: .destructive) { Task { await cleanup.removeSelected() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(confirmationText)
        }
        .cleanupReport(Bindable(cleanup).report)
    }

    private var introduction: some View {
        ContentUnavailableView {
            Label("Find space you can free", systemImage: "internaldrive")
        } description: {
            Text("The scan looks at caches, build output, logs and the Trash. Nothing is deleted until you choose it and confirm.")
        } actions: {
            Button("Scan") { cleanup.scan() }.buttonStyle(.borderedProminent).controlSize(.large)
        }
    }

    private var results: some View {
        List {
            if cleanup.needsFullDiskAccess { accessNotice }
            ForEach(CleanupCategory.allCases) { category in
                let sections = cleanup.sections(in: category)
                if !sections.isEmpty {
                    Section(category.title) {
                        ForEach(sections) { CleanupRuleRow(section: $0) }
                    }
                }
            }
        }
        .disabled(isCleaning)
        .overlay {
            if cleanup.items.isEmpty {
                if cleanup.phase == .scanning {
                    ProgressView("Scanning…")
                } else {
                    ContentUnavailableView("Nothing to clean", systemImage: "checkmark.circle")
                }
            }
        }
        .bottomBar { actionBar }
    }

    private var accessNotice: some View {
        HStack {
            Label("Some folders, such as the Trash, need Full Disk Access.", systemImage: "lock")
            Spacer()
            Button("Open Settings") { SystemSettingsLink.fullDiskAccess.open() }
        }
        .font(.callout)
    }

    private var actionBar: some View {
        Group {
            switch cleanup.phase {
            case .scanning:
                ProgressView().controlSize(.small)
                Text("Scanning, \(Format.disk(cleanup.totalSize)) found so far")
            case let .cleaning(completed, total):
                ProgressView(value: Double(completed), total: Double(total)).frame(width: 140)
                Text("Cleaning \(min(completed + 1, total)) of \(total)")
            case .idle, .ready:
                Text("\(Format.disk(cleanup.totalSize)) found")
                Button("Select safe only") { cleanup.selectSafeItems() }.buttonStyle(.link)
                Button("Clear selection") { cleanup.clearSelection() }.buttonStyle(.link)
            }
            Spacer()
            Button("Clean \(Format.disk(selectedSize))") { isConfirming = true }
                .buttonStyle(.borderedProminent)
                .disabled(cleanup.isBusy || cleanup.selectedItems.isEmpty)
        }
    }

    private var isCleaning: Bool {
        if case .cleaning = cleanup.phase { true } else { false }
    }

    private var selectedSize: Int64 { cleanup.selectedItems.reduce(0) { $0 + $1.size } }

    private var confirmationText: String {
        let permanent = cleanup.selectedSize(removal: .permanent)
        let trash = cleanup.selectedSize(removal: .trash)
        var lines: [String] = []
        if permanent > 0 { lines.append("\(Format.disk(permanent)) is deleted permanently.") }
        if trash > 0 { lines.append("\(Format.disk(trash)) moves to the Trash. Empty the Trash to free that space.") }
        return lines.joined(separator: "\n")
    }

}
