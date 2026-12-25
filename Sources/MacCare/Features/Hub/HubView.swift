// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import SwiftUI

/// A page that can be opened from a grid.
protocol HubItem: Hashable, Identifiable, Sendable {
    var title: String { get }
    /// Shown when the pointer rests on the card.
    var summary: String { get }
    var symbol: String { get }
    var tint: Color { get }
}

/// Cards that belong together.
struct HubSection<Item: HubItem>: Identifiable {
    /// Nil for a page with only one section.
    var title: String?
    let items: [Item]

    var id: [Item] { items }
}

/// What a card says about its page without opening it.
struct HubBadge {
    let text: String
    let status: Status
}

/// Grid of small cards that each open a page, with a back button. Used by Cleaner, Converter and Dev Tools.
struct HubView<Item: HubItem, Page: View>: View {
    let title: String
    let sections: [HubSection<Item>]
    /// The open page. Nil shows the grid.
    @Binding var selection: Item?
    let badge: (Item) -> HubBadge?
    @ViewBuilder let page: (Item) -> Page

    // A `NavigationStack` is not used here, because macOS crashes when the sidebar switches between two of them.
    var body: some View {
        if let item = selection {
            page(item)
                .id(item)
                .navigationTitle(item.title)
                .toolbar {
                    ToolbarItem(placement: .navigation) {
                        Button("Back to \(title)", systemImage: "chevron.left") { selection = nil }
                            .keyboardShortcut("[", modifiers: .command)
                            .help("Back to \(title) (⌘[)")
                    }
                }
        } else {
            grid.navigationTitle(title)
        }
    }

    private var grid: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.large) {
                ForEach(sections) { section in
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        if let title = section.title { Text(title).font(.headline) }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: Spacing.small)], spacing: Spacing.small) {
                            ForEach(section.items) { item in
                                Button { selection = item } label: { HubCard(item: item, badge: badge(item)) }
                                    .buttonStyle(HubCardStyle())
                                    .help(item.summary)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: 1100, alignment: .leading)
            .padding(Spacing.large)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

private struct HubCard<Item: HubItem>: View {
    let item: Item
    let badge: HubBadge?

    var body: some View {
        HStack(spacing: Spacing.small) {
            Image(systemName: item.symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(item.tint.gradient, in: .rect(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.body.weight(.medium)).lineLimit(1)
                if let badge { StatusLabel(text: badge.text, status: badge.status) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        // The same height with and without a badge.
        .frame(maxWidth: .infinity, minHeight: 48)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct HubCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Card(configuration: configuration) }

    private struct Card: View {
        let configuration: Configuration
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .background(.background.secondary, in: .rect(cornerRadius: 10))
                .background(.primary.opacity(isHovered ? 0.05 : 0), in: .rect(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(isHovered ? AnyShapeStyle(.tint.opacity(0.6)) : AnyShapeStyle(.separator.opacity(0.6))) }
                .opacity(configuration.isPressed ? 0.7 : 1)
                .animation(.easeOut(duration: 0.12), value: isHovered)
                .onHover { isHovered = $0 }
        }
    }
}
