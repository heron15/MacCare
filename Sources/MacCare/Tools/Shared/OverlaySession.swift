// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit

/// Covers every screen with a selection view. A selection exists on one screen at a time.
@MainActor
final class OverlaySession<Content: SelectionView> {
    private(set) var views: [(screen: NSScreen, view: Content)] = []
    private var windows: [FloatingPanel] = []

    func open(makeView: (NSScreen) -> (view: Content, background: CGImage?)?) {
        for screen in NSScreen.screens {
            guard let (view, background) = makeView(screen) else { continue }
            let window = FloatingPanel(size: screen.frame.size, isMovable: false)
            window.level = .screenSaver
            window.hasShadow = false
            window.animationBehavior = .none
            window.ignoresMouseEvents = false

            let container = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
            container.wantsLayer = true
            // The picture sits in its own layer, so it is not redrawn while the user drags.
            container.layer?.contents = background
            view.autoresizingMask = [.width, .height]
            container.addSubview(view)
            window.contentView = container
            window.setFrame(screen.frame, display: true)

            view.onBecameActive = { [weak self, weak view] in
                self?.views.filter { $0.view !== view }.forEach { $0.view.model.clear() }
            }
            views.append((screen, view))
            windows.append(window)
        }
        windows.forEach { $0.orderFrontRegardless() }
        let pointerScreen = NSScreen.underPointer
        if let index = views.firstIndex(where: { $0.screen == pointerScreen }) ?? views.indices.first {
            windows[index].makeKey()
            windows[index].makeFirstResponder(views[index].view)
        }
    }

    func close() {
        windows.forEach { $0.close() }
        windows = []
        views = []
    }
}
