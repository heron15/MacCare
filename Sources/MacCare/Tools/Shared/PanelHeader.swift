// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import SwiftUI

/// Title bar of a floating panel: drag it to move the panel, with the close button at the right.
struct PanelHeader<Accessory: View>: View {
    let title: String
    let onClose: () -> Void
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(spacing: Spacing.small) {
            Text(title).font(.headline).lineLimit(1).allowsHitTesting(false)
            Spacer(minLength: Spacing.small)
            accessory
            PanelCloseButton(action: onClose)
        }
        .padding(.leading, Spacing.medium)
        .padding(.trailing, 10)
        .frame(height: 44)
        .movesPanel()
    }
}

extension PanelHeader where Accessory == EmptyView {
    init(title: String, onClose: @escaping () -> Void) {
        self.init(title: title, onClose: onClose) { EmptyView() }
    }
}

struct PanelCloseButton: View {
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(isHovered ? .primary : .secondary)
                .frame(width: 22, height: 22)
                .background(.primary.opacity(isHovered ? 0.16 : 0.08), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Close (esc)")
        .accessibilityLabel("Close")
    }
}

extension View {
    /// Dragging this part moves the panel, also while another app is in front.
    /// Text in it needs `allowsHitTesting(false)`, or it keeps the mouse for itself.
    func movesPanel() -> some View {
        background { PanelDragArea() }
    }

    /// Shared look of all floating panels.
    func panelBackground() -> some View {
        background(.regularMaterial, in: .rect(cornerRadius: 12))
            .clipShape(.rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.separator) }
    }
}

private struct PanelDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) {}

    final class DragView: NSView {
        private var drag: (pointer: CGPoint, origin: CGPoint)?

        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            drag = (window.convertPoint(toScreen: event.locationInWindow), window.frame.origin)
        }

        override func mouseDragged(with event: NSEvent) {
            guard let window, let drag else { return }
            let pointer = window.convertPoint(toScreen: event.locationInWindow)
            window.setFrameOrigin(CGPoint(x: drag.origin.x + pointer.x - drag.pointer.x, y: drag.origin.y + pointer.y - drag.pointer.y))
        }

        override func mouseUp(with event: NSEvent) { drag = nil }
    }
}
