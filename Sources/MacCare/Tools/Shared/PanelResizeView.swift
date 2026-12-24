// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore

/// Invisible frame around a panel that resizes it. Borderless windows have no edges to drag themselves.
final class PanelResizeView: NSView {
    private static let edge: CGFloat = 5
    private static let corner: CGFloat = 14

    private let minimumSize: CGSize
    private var drag: (handle: SelectionModel.Handle, start: CGPoint, frame: CGRect)?

    init(minimumSize: CGSize) {
        self.minimumSize = minimumSize
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Everything but the edges belongs to the content below.
    override func hitTest(_ point: NSPoint) -> NSView? {
        handle(at: convert(point, from: superview)) == nil ? nil : self
    }

    private func handle(at point: CGPoint) -> SelectionModel.Handle? {
        guard bounds.contains(point) else { return nil }
        return SelectionModel.Handle.allCases.first { area(of: $0).contains(point) }
    }

    private func area(of handle: SelectionModel.Handle) -> CGRect {
        let (edge, corner) = (Self.edge, Self.corner)
        let (width, height) = (bounds.width, bounds.height)
        return switch handle {
        case .topLeft: CGRect(x: 0, y: 0, width: edge * 2, height: edge * 2)
        case .topRight: CGRect(x: width - edge * 2, y: 0, width: edge * 2, height: edge * 2)
        case .bottomLeft: CGRect(x: 0, y: height - corner, width: corner, height: corner)
        case .bottomRight: CGRect(x: width - corner, y: height - corner, width: corner, height: corner)
        case .top: CGRect(x: edge * 2, y: 0, width: width - edge * 4, height: edge)
        case .bottom: CGRect(x: corner, y: height - edge, width: width - corner * 2, height: edge)
        case .left: CGRect(x: 0, y: edge * 2, width: edge, height: height - edge * 2 - corner)
        case .right: CGRect(x: width - edge, y: edge * 2, width: edge, height: height - edge * 2 - corner)
        }
    }

    override func resetCursorRects() {
        SelectionModel.Handle.allCases.forEach { addCursorRect(area(of: $0), cursor: $0.cursor) }
    }

    override func mouseDown(with event: NSEvent) {
        guard let window, let handle = handle(at: convert(event.locationInWindow, from: nil)) else { return }
        drag = (handle, window.convertPoint(toScreen: event.locationInWindow), window.frame)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, let drag else { return }
        let point = window.convertPoint(toScreen: event.locationInWindow)
        // Handles count from the top, AppKit's screen coordinates from the bottom.
        let original = CGRect(x: drag.frame.minX, y: -drag.frame.maxY, width: drag.frame.width, height: drag.frame.height)
        let resized = drag.handle.resize(
            original, by: CGSize(width: point.x - drag.start.x, height: drag.start.y - point.y), minimumSize: minimumSize
        )
        window.setFrame(CGRect(x: resized.minX, y: -resized.maxY, width: resized.width, height: resized.height), display: true)
    }

    override func mouseUp(with event: NSEvent) { drag = nil }
}

extension SelectionModel.Handle {
    var cursor: NSCursor {
        let position: NSCursor.FrameResizePosition = switch self {
        case .topLeft: .topLeft
        case .top: .top
        case .topRight: .topRight
        case .right: .right
        case .bottomRight: .bottomRight
        case .bottom: .bottom
        case .bottomLeft: .bottomLeft
        case .left: .left
        }
        return .frameResize(position: position, directions: .all)
    }
}
