// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import SwiftUI

/// Window that floats above other apps and can take key presses without making MacCare the active app.
/// The app the user was working in stays active, so pasting still goes there.
final class FloatingPanel: NSPanel {
    /// Sees key presses before the content does. Return true when handled.
    var onKeyDown: ((NSEvent) -> Bool)?
    var onEscape: (() -> Void)?
    var onResignKey: (() -> Void)?

    private let minimumSize: CGSize?
    private var framePreference: Preference<CGRect?>?

    /// With a `minimumSize` the user can resize the panel by its edges.
    init(size: CGSize, minimumSize: CGSize? = nil, isMovable: Bool = true) {
        self.minimumSize = minimumSize
        super.init(
            contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        NotificationCenter.default.addObserver(self, selector: #selector(didMove), name: NSWindow.didMoveNotification, object: self)
        level = .floating
        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovableByWindowBackground = isMovable
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        animationBehavior = .utilityWindow
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    override var canBecomeKey: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, onKeyDown?(event) == true { return }
        super.sendEvent(event)
    }

    override func cancelOperation(_ sender: Any?) { onEscape?() }

    override func resignKey() {
        super.resignKey()
        onResignKey?()
    }

    func setContent(_ view: some View) {
        let hosting = NSHostingView(rootView: view)
        contentView = hosting
        guard let minimumSize else { return }
        // The window decides the size, not the content.
        hosting.sizingOptions = []
        let handles = PanelResizeView(minimumSize: minimumSize)
        handles.frame = hosting.bounds
        handles.autoresizingMask = [.width, .height]
        hosting.addSubview(handles)
    }

    /// Opens where the user last left the panel, or next to the pointer the first time.
    /// From then on every move and resize is saved under `key`.
    func rememberFrame(key: String) {
        // AppKit's own frame autosave shifts panels when several screens are connected.
        let preference = Preference<CGRect?>(key: key, defaultValue: nil)
        if let saved = preference.load(), let screen = NSScreen.screens.first(where: { $0.visibleFrame.intersects(saved) }) {
            let size = minimumSize.map { CGSize(width: max(saved.width, $0.width), height: max(saved.height, $0.height)) } ?? frame.size
            setFrame(CGRect(origin: saved.origin, size: size), display: false)
            keepInside(screen.visibleFrame)
        } else {
            moveNearPointer()
        }
        framePreference = preference
    }

    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        super.setFrame(frameRect, display: flag)
        framePreference?.save(frame)
    }

    /// Dragging moves the window without calling `setFrame`.
    @objc private func didMove() { framePreference?.save(frame) }

    /// Places the panel next to the pointer, fully inside that screen.
    func moveNearPointer() {
        let pointer = NSEvent.mouseLocation
        setFrameOrigin(CGPoint(x: pointer.x + 12, y: pointer.y - frame.height - 12))
        keepInside(NSScreen.underPointer.visibleFrame.insetBy(dx: 8, dy: 8))
    }

    private func keepInside(_ area: CGRect) {
        let size = CGSize(width: min(frame.width, area.width), height: min(frame.height, area.height))
        let origin = CGPoint(
            x: min(max(frame.minX, area.minX), area.maxX - size.width),
            y: min(max(frame.minY, area.minY), area.maxY - size.height)
        )
        setFrame(CGRect(origin: origin, size: size), display: false)
    }
}

extension NSScreen {
    static var underPointer: NSScreen {
        screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? main ?? screens[0]
    }

    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    /// Converts a rectangle measured from this screen's top left to AppKit's global coordinates.
    func globalRect(fromTopLeft rect: CGRect) -> CGRect {
        CGRect(x: frame.minX + rect.minX, y: frame.maxY - rect.maxY, width: rect.width, height: rect.height)
    }
}
