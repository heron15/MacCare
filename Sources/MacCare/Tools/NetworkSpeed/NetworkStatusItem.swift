// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

/// Shows upload and download speed in two small lines in the menu bar. A click opens the details.
@MainActor
final class NetworkStatusItem: NSObject, NSPopoverDelegate {
    private let store: NetworkSpeedStore
    private var item: NSStatusItem?
    private var popover: NSPopover?
    private var shown: [String] = []
    private var closedAt = ContinuousClock.now - .seconds(1)

    init(store: NetworkSpeedStore) {
        self.store = store
        super.init()
    }

    func setVisible(_ isVisible: Bool) {
        guard isVisible != (item != nil) else { return }
        if isVisible {
            // With a fixed length macOS does not lay out the menu bar again after every change.
            let item = NSStatusBar.system.statusItem(withLength: NetworkSpeedImage.size.width + 8)
            item.autosaveName = "NetworkSpeed"
            item.button?.target = self
            item.button?.action = #selector(togglePopover)
            item.button?.imagePosition = .imageOnly
            self.item = item
            store.onChange = { [weak self] in self?.refresh() }
            refresh()
        } else {
            store.onChange = {}
            popover?.close()
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
            shown = []
        }
    }

    private func refresh() {
        guard let button = item?.button else { return }
        let texts = [store.unit.text(store.rate.upload), store.unit.text(store.rate.download)]
        // Drawing is the only real work here, so it is skipped while the numbers stay the same.
        guard texts != shown else { return }
        shown = texts
        button.image = NetworkSpeedImage.make(upload: texts[0], download: texts[1])
        button.setAccessibilityLabel("Network speed. Download \(texts[1]), upload \(texts[0])")
    }

    @objc private func togglePopover() {
        if let popover { return popover.close() }
        // The click that closes the details also reaches this button. It must not open them again.
        guard ContinuousClock.now - closedAt > .milliseconds(300) else { return }
        guard let button = item?.button else { return }
        let popover = NSPopover()
        popover.behavior = .transient
        popover.delegate = self
        popover.contentViewController = NSHostingController(rootView: NetworkSpeedView().environment(store))
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        self.popover = popover
        store.watchApps()
    }

    /// Everything the popover needed is released again.
    func popoverDidClose(_ notification: Notification) {
        popover = nil
        closedAt = .now
        store.stopWatchingApps()
    }
}

enum NetworkSpeedImage {
    /// Never changed, and fonts and colors may be used from any thread.
    private nonisolated(unsafe) static let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .medium), .foregroundColor: NSColor.black,
    ]
    private static let lineHeight: CGFloat = 10
    /// Wide enough for the longest text, so other menu bar items never move.
    static let size = CGSize(
        width: 9 + (["888 MB/s", "88.8 MB/s", "888 Mbps", "88.8 Mbps"].map(width).max() ?? 48), height: 2 * lineHeight
    )

    /// Drawn once into a bitmap, because macOS shows the item on every screen and would draw it again for each.
    static func make(upload: String, download: String) -> NSImage {
        let image = NSImage(size: size)
        // macOS colors it to match the menu bar.
        image.isTemplate = true
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return image }
        bitmap.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        draw("↑", upload, y: lineHeight)
        draw("↓", download, y: 0)
        NSGraphicsContext.restoreGraphicsState()
        image.addRepresentation(bitmap)
        return image
    }

    private static func draw(_ arrow: String, _ text: String, y: CGFloat) {
        (arrow as NSString).draw(at: CGPoint(x: 0, y: y - 0.5), withAttributes: attributes)
        (text as NSString).draw(at: CGPoint(x: size.width - width(text), y: y - 0.5), withAttributes: attributes)
    }

    private static func width(_ text: String) -> CGFloat { ceil((text as NSString).size(withAttributes: attributes).width) }
}
