import AppKit
import SwiftUI

/// Window that floats above other apps and can take key presses without making MacCare the active app.
/// The app the user was working in stays active, so pasting still goes there.
final class FloatingPanel: NSPanel {
    /// Sees key presses before the content does. Return true when handled.
    var onKeyDown: ((NSEvent) -> Bool)?
    var onEscape: (() -> Void)?
    var onResignKey: (() -> Void)?

    init(size: CGSize, isMovable: Bool = true) {
        super.init(
            contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered, defer: false
        )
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
        contentView = NSHostingView(rootView: view)
    }

    /// Places the panel next to the pointer, fully inside that screen.
    func moveNearPointer() {
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.underPointer.visibleFrame
        var origin = CGPoint(x: pointer.x + 12, y: pointer.y - frame.height - 12)
        origin.x = min(max(origin.x, screen.minX + 8), screen.maxX - frame.width - 8)
        origin.y = min(max(origin.y, screen.minY + 8), screen.maxY - frame.height - 8)
        setFrameOrigin(origin)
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

extension View {
    /// Shared look of all floating panels.
    func panelBackground() -> some View {
        background(.regularMaterial, in: .rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.separator) }
    }
}
