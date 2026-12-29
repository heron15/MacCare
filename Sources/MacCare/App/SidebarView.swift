// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import SwiftUI

/// The sidebar of the main window.
///
/// Rows are buttons and not a `List` selection, because a list does not report a click on the row that is already
/// selected. That click is what leads back from an inner page.
struct SidebarView: View {
    @Environment(AppRouter.self) private var router
    @FocusState private var isFocused: Bool

    var body: some View {
        // Stacked and not `safeAreaInset`, which leaves an empty band below the header here.
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 1) {
                        group("Mac", AppSection.care)
                        group("Tools", AppSection.tools)
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, Spacing.small)
                }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: router.section) { _, section in proxy.scrollTo(section) }
            }
            Divider().padding(.horizontal, 10)
            row(.about).padding(10)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onMoveCommand(perform: move)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sidebar")
    }

    private var header: some View {
        HStack(spacing: Spacing.small) {
            LogoView(size: 28)
            Text("MacCare").font(.system(size: 15, weight: .semibold))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 2)
    }

    @ViewBuilder
    private func group(_ title: String, _ sections: [AppSection]) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.leading, 8)
            .padding(.top, 10)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
        ForEach(sections, content: row)
    }

    private func row(_ section: AppSection) -> some View {
        let isSelected = router.section == section
        return Button {
            isFocused = true
            router.select(section)
        } label: {
            HStack(spacing: 9) {
                IconTile(symbol: section.symbol, tint: section.tint, size: 22)
                Text(section.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(SidebarRowStyle(isSelected: isSelected))
        // The whole sidebar takes the keyboard, and the arrow keys move inside it.
        .focusable(false)
        .help(isSelected && router.isInnerPageOpen ? "Back to \(section.title)" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .id(section)
    }

    private func move(_ direction: MoveCommandDirection) {
        let all = AppSection.all
        guard let index = all.firstIndex(of: router.section) else { return }
        switch direction {
        case .up where index > 0: router.section = all[index - 1]
        case .down where index < all.count - 1: router.section = all[index + 1]
        default: break
        }
    }
}

private struct SidebarRowStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration, isSelected: isSelected) }

    private struct Row: View {
        let configuration: Configuration
        let isSelected: Bool
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 30)
                .background(.primary.opacity(fill), in: .rect(cornerRadius: 8))
                .contentShape(.rect)
                .onHover { isHovered = $0 }
        }

        private var fill: Double {
            if configuration.isPressed { return 0.15 }
            if isSelected { return 0.11 }
            return isHovered ? 0.05 : 0
        }
    }
}

private extension AppSection {
    var tint: Color {
        switch self {
        case .overview: .blue
        case .processes: .indigo
        case .cleaner: .teal
        case .converter: .green
        case .rename: .mint
        case .devTools: .gray
        case .about: .gray
        case let .tool(tool):
            switch tool {
            case .clipboard: .orange
            case .screenshot: .blue
            case .textCapture: .purple
            case .recorder: .red
            case .colorPicker: .pink
            case .shelf: .brown
            case .snippets: .indigo
            case .networkSpeed: .cyan
            case .quickSearch: .gray
            }
        }
    }
}
