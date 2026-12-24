// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

struct ShelfView: View {
    @Environment(ShelfStore.self) private var shelf
    @State private var isTargeted = false

    var body: some View {
        @Bindable var shelf = shelf
        VStack(spacing: 0) {
            PanelHeader(title: "File Shelf", onClose: shelf.closePanel) {
                Picker("When dragged out", selection: $shelf.mode) {
                    Text("Move").tag(TransferMode.move)
                    Text("Copy").tag(TransferMode.copy)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            Divider()
            if shelf.files.isEmpty { emptyState } else { files }
        }
        .frame(width: ShelfStore.panelSize.width, height: ShelfStore.panelSize.height)
        .panelBackground()
        .overlay {
            if isTargeted { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.accentColor, lineWidth: 3) }
        }
        .dropDestination(for: URL.self) { urls, _ in
            shelf.add(urls)
            return true
        } isTargeted: { isTargeted = $0 }
    }

    private var emptyState: some View {
        ContentUnavailableView(
            "Drop files here", systemImage: "tray.and.arrow.down", description: Text("Then open the target folder and drag them out.")
        )
        .allowsHitTesting(false)
        // Fills the panel, so the header stays at the top.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .movesPanel()
    }

    private var files: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(shelf.files, id: \.self) { ShelfRow(file: $0) }
                }
                .padding(Spacing.small)
            }
            Divider()
            HStack {
                Label("Drag all \(shelf.files.count)", systemImage: "square.stack.3d.up")
                    .padding(.horizontal, Spacing.medium)
                    .padding(.vertical, Spacing.small)
                    .background(.quaternary, in: .rect(cornerRadius: 6))
                    .overlay { FileDragSource(files: shelf.files, mode: shelf.mode, onDropped: shelf.remove) }
                Spacer()
                Menu("More", systemImage: "ellipsis.circle") {
                    Button(shelf.mode == .move ? "Move All to…" : "Copy All to…") { Task { await shelf.transferAll() } }
                    Button("Clear Shelf") { shelf.remove(shelf.files) }
                }
                .labelStyle(.iconOnly)
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(shelf.isTransferring)
            }
            .font(.callout)
            .padding(Spacing.medium)
        }
    }
}

private struct ShelfRow: View {
    let file: URL
    @Environment(ShelfStore.self) private var shelf

    var body: some View {
        HStack(spacing: Spacing.small) {
            HStack(spacing: Spacing.small) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: file.path)).resizable().frame(width: 28, height: 28)
                Text(file.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .overlay { FileDragSource(files: [file], mode: shelf.mode, onDropped: shelf.remove) }
            Button("Remove from shelf", systemImage: "xmark.circle.fill") { shelf.remove([file]) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
        }
        .padding(Spacing.small)
        .help(file.path)
    }
}
