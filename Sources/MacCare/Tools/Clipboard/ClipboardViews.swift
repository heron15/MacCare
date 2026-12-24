import AppKit
import MacCareCore
import SwiftUI

struct ClipboardPanelView: View {
    @Environment(ClipboardStore.self) private var store
    @Environment(ClipboardPanelController.self) private var controller
    @FocusState private var isSearching: Bool

    var body: some View {
        @Bindable var store = store
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search what you copied", text: $store.search).textFieldStyle(.plain).focused($isSearching)
            }
            .font(.title3)
            .padding(Spacing.medium)
            Divider()
            if store.items.isEmpty {
                ContentUnavailableView(
                    store.search.isEmpty ? "Nothing copied yet" : "Nothing found", systemImage: "doc.on.clipboard"
                )
            } else {
                list
            }
            Divider()
            Text("↩ paste   ⌘1–9 paste   ⌘⌫ delete   esc close")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(Spacing.small)
        }
        .frame(width: 420, height: 460)
        .panelBackground()
        .onAppear { isSearching = true }
        .onChange(of: store.items) { old, new in
            if !new.contains(where: { $0.id == controller.selectedID }) || old.isEmpty { controller.selectedID = new.first?.id }
        }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(store.items.enumerated()), id: \.element.id) { index, item in
                        ClipboardRow(item: item, number: index < 9 ? index + 1 : nil, isSelected: item.id == controller.selectedID)
                            .onTapGesture { controller.use(item) }
                            .id(item.id)
                    }
                }
                .padding(Spacing.small)
            }
            .onChange(of: controller.selectedID) { _, id in if let id { proxy.scrollTo(id) } }
        }
    }
}

/// One entry, used in the panel and on the tool page.
struct ClipboardRow: View {
    let item: ClipboardItem
    var number: Int?
    var isSelected = false
    @Environment(ClipboardStore.self) private var store
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: Spacing.medium) {
            content
            Spacer(minLength: 0)
            if isHovered {
                Button(item.isPinned ? "Unpin" : "Pin", systemImage: item.isPinned ? "pin.slash" : "pin") {
                    store.setPinned(!item.isPinned, item: item)
                }
                Button("Delete", systemImage: "trash") { store.delete(item) }
            } else if item.isPinned {
                Image(systemName: "pin.fill").foregroundStyle(.secondary)
            } else if let number {
                Text("⌘\(number)").font(.caption).foregroundStyle(.tertiary)
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, Spacing.small)
        .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
        .background(isSelected ? AnyShapeStyle(.selection) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 6))
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button(item.isPinned ? "Unpin" : "Pin") { store.setPinned(!item.isPinned, item: item) }
            Button("Delete", role: .destructive) { store.delete(item) }
        }
        .help(item.date.formatted(date: .abbreviated, time: .shortened))
    }

    @ViewBuilder
    private var content: some View {
        switch item.kind {
        case .text:
            Text(item.preview.replacing("\n", with: " ")).lineLimit(2)
        case .files:
            Label(item.preview, systemImage: "doc").labelStyle(.titleAndIcon).lineLimit(1)
        case .image:
            if let data = item.thumbnail, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: 160, maxHeight: 54, alignment: .leading)
            }
            Text(Format.disk(item.size)).font(.caption).foregroundStyle(.secondary)
        }
    }
}
