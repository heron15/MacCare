// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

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
            PanelHeader(title: "Clipboard", onClose: controller.close)
            searchField
            Divider()
            if store.items.isEmpty { emptyState } else { list }
            Divider()
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .panelBackground()
        .onAppear { isSearching = true }
        .onChange(of: store.items) { old, new in
            if !new.contains(where: { $0.id == controller.selectedID }) || old.isEmpty { controller.selectedID = new.first?.id }
        }
    }

    private var searchField: some View {
        @Bindable var store = store
        return HStack(spacing: Spacing.small) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search", text: $store.search).textFieldStyle(.plain).focused($isSearching)
            if !store.search.isEmpty {
                Button("Clear search", systemImage: "xmark.circle.fill") { store.search = "" }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(.primary.opacity(0.07), in: .rect(cornerRadius: 7))
        .padding(.horizontal, Spacing.medium)
        .padding(.bottom, 10)
    }

    private var emptyState: some View {
        ContentUnavailableView(
            store.search.isEmpty ? "Nothing copied yet" : "Nothing found",
            systemImage: store.search.isEmpty ? "doc.on.clipboard" : "magnifyingglass"
        )
        .allowsHitTesting(false)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .movesPanel()
    }

    /// The hints give way first when the panel is narrow.
    private var footer: some View {
        HStack(spacing: Spacing.medium) {
            Text("^[\(store.items.count) item](inflect: true)")
            Spacer(minLength: 0)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.medium) {
                    KeyHint(keys: "↩", action: "Paste")
                    KeyHint(keys: "⌘⌫", action: "Delete")
                }
                KeyHint(keys: "↩", action: "Paste")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .padding(.horizontal, Spacing.medium)
        .frame(height: 30)
        .allowsHitTesting(false)
        .movesPanel()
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

private struct KeyHint: View {
    let keys: String
    let action: String

    var body: some View {
        HStack(spacing: 4) {
            Text(keys)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(.primary.opacity(0.08), in: .rect(cornerRadius: 4))
            Text(action)
        }
        .fixedSize()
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
        HStack(spacing: 10) {
            Image(systemName: item.symbol)
                .font(.system(size: 13))
                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                .frame(width: 28, height: 28)
                .background(isSelected ? .white.opacity(0.2) : .primary.opacity(0.07), in: .rect(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                content
                Text(details).font(.caption).foregroundStyle(secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            trailing
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .foregroundStyle(isSelected ? .white : .primary)
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background, in: .rect(cornerRadius: 8))
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button(item.isPinned ? "Unpin" : "Pin") { store.setPinned(!item.isPinned, item: item) }
            Button("Delete", role: .destructive) { store.delete(item) }
        }
        .help(item.date.formatted(date: .abbreviated, time: .shortened))
    }

    private var background: Color {
        if isSelected { return .accentColor }
        return isHovered ? .primary.opacity(0.06) : .clear
    }

    private var secondary: AnyShapeStyle {
        isSelected ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary)
    }

    @ViewBuilder
    private var trailing: some View {
        if isHovered {
            HStack(spacing: 10) {
                Button(item.isPinned ? "Unpin" : "Pin", systemImage: item.isPinned ? "pin.slash" : "pin") {
                    store.setPinned(!item.isPinned, item: item)
                }
                Button("Delete", systemImage: "trash") { store.delete(item) }
            }
        } else if item.isPinned {
            Image(systemName: "pin.fill").foregroundStyle(secondary)
        } else if let number {
            Text("⌘\(number)").font(.caption).monospacedDigit().foregroundStyle(secondary)
        }
    }

    @ViewBuilder
    private var content: some View {
        if item.kind == .image, let data = item.thumbnail, let image = NSImage(data: data) {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 180, maxHeight: 60, alignment: .leading)
                .clipShape(.rect(cornerRadius: 4))
        } else {
            Text(item.kind == .image ? "Image" : item.preview.replacing("\n", with: " ")).lineLimit(1)
        }
    }

    private var details: String {
        let source = item.sourceBundleID.map(AppNames.name(of:))
        let size = item.kind == .image ? Format.disk(item.size) : nil
        return [source, size, item.date.formatted(.relative(presentation: .named))].compactMap(\.self).joined(separator: " · ")
    }
}

private extension ClipboardItem {
    var symbol: String {
        switch kind {
        case .text: preview.hasPrefix("https://") || preview.hasPrefix("http://") ? "link" : "text.alignleft"
        case .image: "photo"
        case .files: "doc"
        }
    }
}
