// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

/// Lets the user drag real files to Finder or any app. SwiftUI's own dragging cannot carry several
/// files or decide between moving and copying.
struct FileDragSource: NSViewRepresentable {
    let files: [URL]
    let mode: TransferMode
    /// Called with the files once another app has accepted them.
    let onDropped: ([URL]) -> Void

    func makeNSView(context: Context) -> DragView { DragView() }

    func updateNSView(_ view: DragView, context: Context) {
        view.files = files
        view.mode = mode
        view.onDropped = onDropped
    }

    final class DragView: NSView, NSDraggingSource {
        var files: [URL] = []
        var mode = TransferMode.move
        var onDropped: ([URL]) -> Void = { _ in }
        private var isDragging = false

        /// Without this, dragging a file would move the shelf window instead.
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {}

        override func mouseDragged(with event: NSEvent) {
            guard !isDragging, !files.isEmpty else { return }
            isDragging = true
            let point = convert(event.locationInWindow, from: nil)
            let items = files.enumerated().map { index, file in
                let item = NSDraggingItem(pasteboardWriter: file as NSURL)
                let offset = CGFloat(min(index, 5)) * 4
                item.setDraggingFrame(
                    CGRect(x: point.x - 16 + offset, y: point.y - 16 - offset, width: 32, height: 32),
                    contents: NSWorkspace.shared.icon(forFile: file.path)
                )
                return item
            }
            beginDraggingSession(with: items, event: event, source: self)
        }

        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            guard context == .outsideApplication else { return [] }
            // Apps such as Mail only accept copies, so copying stays possible in move mode.
            // Finder chooses to move when both are offered on the same disk.
            return mode == .move ? [.move, .copy, .generic] : .copy
        }

        func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
            isDragging = false
            if !operation.isEmpty { onDropped(files) }
        }
    }
}
