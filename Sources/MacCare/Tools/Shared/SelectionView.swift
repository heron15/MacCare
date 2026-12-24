// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore

/// Lets the user draw, move and resize a rectangle on a dimmed screen.
/// Used directly to choose a recording area, and extended by the screenshot tool.
class SelectionView: NSView {
    var model: SelectionModel { didSet { if model != oldValue { selectionDidChange() } } }
    var onCancel: () -> Void = {}
    /// Return key or double click on the selection.
    var onConfirm: () -> Void = {}
    /// The user started working on this screen.
    var onBecameActive: () -> Void = {}

    private var toolbar: NSView?

    init(size: CGSize) {
        model = SelectionModel(bounds: CGRect(origin: .zero, size: size))
        super.init(frame: CGRect(origin: .zero, size: size))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func selectionDidChange() {
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
        layoutToolbar()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { layoutToolbar() }
    }

    // MARK: - Toolbar

    /// For subclasses: buttons shown next to the selection.
    func makeToolbar() -> NSView? { nil }
    var showsToolbarWithoutSelection: Bool { false }

    private func layoutToolbar() {
        guard !model.isDragging, model.rect != nil || showsToolbarWithoutSelection else {
            toolbar?.isHidden = true
            return
        }
        if toolbar == nil, let view = makeToolbar() {
            addSubview(view)
            toolbar = view
        }
        guard let toolbar else { return }
        toolbar.isHidden = false
        let size = toolbar.fittingSize
        toolbar.frame = CGRect(origin: toolbarOrigin(size), size: size)
    }

    private func toolbarOrigin(_ size: CGSize) -> CGPoint {
        guard let rect = model.rect else { return CGPoint(x: bounds.midX - size.width / 2, y: bounds.midY + 24) }
        let x = min(max(rect.maxX - size.width, 8), bounds.width - size.width - 8)
        // Below the selection, else above it, else inside at the bottom, clear of the Dock.
        let y = if rect.maxY + size.height + 16 <= bounds.height { rect.maxY + 8 }
        else if rect.minY - size.height - 36 >= 0 { rect.minY - size.height - 36 }
        else { max(rect.minY + 8, rect.maxY - size.height - bottomInset - 12) }
        return CGPoint(x: x, y: y)
    }

    private var bottomInset: CGFloat {
        guard let screen = window?.screen else { return 0 }
        return screen.visibleFrame.minY - screen.frame.minY
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.setFillColor(CGColor(gray: 0, alpha: 0.45))
        context.addRect(bounds)
        if let rect = model.rect { context.addRect(rect) }
        context.fillPath(using: .evenOdd)

        guard let rect = model.rect else {
            drawHint()
            return
        }
        // Fully clear pixels would let clicks through to the app below.
        context.setFillColor(CGColor(gray: 0, alpha: 0.01))
        context.fill(rect)
        drawSelectionContent(in: context)

        context.setStrokeColor(.white)
        context.setLineWidth(1)
        context.stroke(rect.insetBy(dx: -0.5, dy: -0.5))
        for handle in SelectionModel.Handle.allCases {
            guard let position = model.position(of: handle) else { continue }
            let square = CGRect(x: position.x - 3.5, y: position.y - 3.5, width: 7, height: 7)
            context.setFillColor(.white)
            context.fill(square)
            context.setStrokeColor(CGColor(gray: 0, alpha: 0.6))
            context.stroke(square)
        }
        drawLabel("\(Int(rect.width)) × \(Int(rect.height))", at: CGPoint(x: rect.minX, y: rect.minY > 30 ? rect.minY - 28 : rect.minY + 6))
    }

    /// For subclasses: drawn inside the selection, below its border.
    func drawSelectionContent(in context: CGContext) {}

    /// Shown until something is selected.
    var hint: String { "Drag to select an area. Esc to cancel." }

    private func drawHint() {
        let size = labelSize(hint)
        drawLabel(hint, at: CGPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2))
    }

    private static let labelAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.white,
    ]

    private func labelSize(_ text: String) -> CGSize {
        let size = (text as NSString).size(withAttributes: Self.labelAttributes)
        return CGSize(width: size.width + 14, height: size.height + 8)
    }

    private func drawLabel(_ text: String, at point: CGPoint) {
        let rect = CGRect(origin: point, size: labelSize(text))
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5).fill()
        (text as NSString).draw(at: CGPoint(x: rect.minX + 7, y: rect.minY + 4), withAttributes: Self.labelAttributes)
    }

    // MARK: - Mouse

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        onBecameActive()
        let point = convert(event.locationInWindow, from: nil)
        if event.clickCount == 2, model.target(at: point) == .inside { return onConfirm() }
        model.beginDrag(at: point)
    }

    override func mouseDragged(with event: NSEvent) {
        model.drag(to: convert(event.locationInWindow, from: nil))
    }

    override func mouseUp(with event: NSEvent) {
        if model.isDragging { model.endDrag() }
    }

    override func rightMouseDown(with event: NSEvent) { onCancel() }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
        guard let rect = model.rect else { return }
        addCursorRect(rect, cursor: insideCursor)
        for handle in SelectionModel.Handle.allCases {
            guard let position = model.position(of: handle) else { continue }
            addCursorRect(CGRect(x: position.x - 9, y: position.y - 9, width: 18, height: 18), cursor: handle.cursor)
        }
    }

    var insideCursor: NSCursor { .openHand }

    // MARK: - Keyboard

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: onCancel()
        case 36, 76: onConfirm()
        default: break
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "a" else { return false }
        onBecameActive()
        model.selectAll()
        return true
    }
}
