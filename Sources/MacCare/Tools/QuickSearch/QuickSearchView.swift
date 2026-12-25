// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import SwiftUI

struct QuickSearchView: View {
    @Environment(QuickSearchController.self) private var controller
    @FocusState private var isFocused: Bool

    var body: some View {
        @Bindable var controller = controller
        VStack(spacing: 0) {
            HStack(spacing: Spacing.medium) {
                Image(systemName: "magnifyingglass").font(.title2).foregroundStyle(.secondary)
                TextField("Search", text: $controller.query, prompt: Text("Apps, files, tools, copies and sums")).textFieldStyle(.plain).font(.title2).focused($isFocused)
            }
            .padding(.horizontal, Spacing.medium)
            .frame(height: 52)
            Divider()
            if controller.results.isEmpty {
                ContentUnavailableView("Nothing found", systemImage: "magnifyingglass").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                list
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .panelBackground()
        .onAppear { isFocused = true }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(controller.results) { item in
                        row(item).onTapGesture { controller.use(item) }.id(item.id)
                    }
                }
                .padding(Spacing.small)
            }
            .onChange(of: controller.selectedID) { _, id in if let id { proxy.scrollTo(id) } }
        }
    }

    private func row(_ item: SearchItem) -> some View {
        let isSelected = item.id == controller.selectedID
        return HStack(spacing: Spacing.medium) {
            if let path = item.iconPath {
                // macOS keeps icons ready, and only the rows on screen ask for one.
                Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: 22, height: 22)
            } else {
                Image(systemName: item.symbol).frame(width: 22)
            }
            Text(item.title).lineLimit(1).truncationMode(.middle)
            Spacer()
            Text(item.kind).lineLimit(1).truncationMode(.head).frame(maxWidth: 260, alignment: .trailing).font(.caption).foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
        }
        .foregroundStyle(isSelected ? .white : .primary)
        .padding(.horizontal, 10)
        .frame(height: 34)
        .background(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 7))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
