import AppKit
import MacCareCore
import SwiftUI

/// A frozen screen with a selection that can be drawn on.
final class ScreenshotView: SelectionView, NSTextFieldDelegate {
    enum Command { case copy, save, cancel }

    let editor = ScreenshotEditor()
    let image: CGImage
    var onCommand: (Command) -> Void = { _ in }

    /// Made on first use, since most screenshots hide nothing.
    private lazy var pixelated = AnnotationRenderer.pixelate(image, blockSize: 12 * CGFloat(image.width) / bounds.width)
    private var current: Annotation?
    private var dragStart = CGPoint.zero
    private var textField: NSTextField?
    private var toolbar: NSHostingView<ScreenshotToolbar>?

    init(image: CGImage, size: CGSize) {
        self.image = image
        super.init(size: size)
        editor.onChange = { [weak self] in self?.needsDisplay = true }
    }

    override var hint: String { "Drag to select an area. ⌘A for the whole screen. Esc to cancel." }

    /// The selected part with all drawings, at full resolution.
    func export() -> CGImage? {
        commitText()
        guard let selection = model.rect else { return nil }
        return AnnotationRenderer.export(
            image: image, screen: bounds, selection: selection, annotations: editor.document.annotations, pixelated: pixelatedIfNeeded
        )
    }

    private var annotations: [Annotation] { editor.document.annotations + (current.map { [$0] } ?? []) }

    private var pixelatedIfNeeded: CGImage? {
        annotations.contains { if case .pixelate = $0.shape { true } else { false } } ? pixelated : nil
    }

    override func drawSelectionContent(in context: CGContext) {
        guard let rect = model.rect else { return }
        context.saveGState()
        context.clip(to: rect)
        AnnotationRenderer.draw(annotations, in: context, screen: bounds, pixelated: pixelatedIfNeeded)
        context.restoreGState()
    }

    // MARK: - Mouse

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let hadText = textField != nil
        commitText()
        let target = model.target(at: point)

        if target == .inside, let tool = editor.tool {
            onBecameActive()
            window?.makeKey()
            if tool == .text {
                if !hadText { beginText(at: point) }
            } else {
                dragStart = point
                current = annotation(tool, to: point)
            }
            return
        }
        // Clicking next to the selection must not throw drawings away.
        if target == .outside, editor.document.canUndo { return }
        super.mouseDown(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard current != nil, let tool = editor.tool else { return super.mouseDragged(with: event) }
        current = annotation(tool, to: convert(event.locationInWindow, from: nil))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let finished = current else { return super.mouseUp(with: event) }
        current = nil
        let end = convert(event.locationInWindow, from: nil)
        if hypot(end.x - dragStart.x, end.y - dragStart.y) > 2 || finished.isFreehand { editor.document.add(finished) }
        needsDisplay = true
    }

    private func annotation(_ tool: DrawingTool, to point: CGPoint) -> Annotation {
        let rect = CGRect(
            x: min(dragStart.x, point.x), y: min(dragStart.y, point.y), width: abs(point.x - dragStart.x), height: abs(point.y - dragStart.y)
        )
        let shape: Annotation.Shape = switch tool {
        case .pen: .pen(freehandPoints + [point])
        case .marker: .marker(freehandPoints + [point])
        case .line: .line(from: dragStart, to: point)
        case .arrow: .arrow(from: dragStart, to: point)
        case .rectangle: .rectangle(rect)
        case .ellipse: .ellipse(rect)
        case .pixelate: .pixelate(rect)
        case .text: .text("", at: point)
        }
        return Annotation(shape: shape, color: editor.color, lineWidth: editor.lineWidth)
    }

    private var freehandPoints: [CGPoint] {
        switch current?.shape {
        case let .pen(points), let .marker(points): points
        default: []
        }
    }

    override var insideCursor: NSCursor {
        switch editor.tool {
        case nil: .openHand
        case .text: .iBeam
        default: .crosshair
        }
    }

    // MARK: - Text

    private func beginText(at point: CGPoint) {
        let field = NSTextField()
        let attributes = AnnotationRenderer.textAttributes(color: editor.color, lineWidth: editor.lineWidth)
        field.font = attributes[.font] as? NSFont
        field.textColor = attributes[.foregroundColor] as? NSColor
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.placeholderString = "Type here"
        field.delegate = self
        let height = field.intrinsicContentSize.height
        field.frame = CGRect(x: point.x - 2, y: point.y - height / 2, width: max(160, (model.rect?.maxX ?? bounds.maxX) - point.x), height: height)
        addSubview(field)
        textField = field
        window?.makeFirstResponder(field)
    }

    private func commitText() {
        guard let field = textField else { return }
        textField = nil
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        // Text fields draw their text two points inside their frame.
        let origin = CGPoint(x: field.frame.minX + 2, y: field.frame.minY)
        field.removeFromSuperview()
        window?.makeFirstResponder(self)
        if !text.isEmpty {
            editor.document.add(Annotation(shape: .text(text, at: origin), color: editor.color, lineWidth: editor.lineWidth))
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard [#selector(NSResponder.insertNewline(_:)), #selector(NSResponder.cancelOperation(_:))].contains(selector) else { return false }
        commitText()
        return true
    }

    // MARK: - Keyboard

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // While typing, ⌘C and ⌘Z belong to the text.
        guard textField == nil, event.modifierFlags.contains(.command) else { return super.performKeyEquivalent(with: event) }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "c": onCommand(.copy)
        case "s": onCommand(.save)
        case "z": if event.modifierFlags.contains(.shift) { editor.document.redo() } else { editor.document.undo() }
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    // MARK: - Toolbar

    override func selectionDidChange() {
        super.selectionDidChange()
        guard let rect = model.rect, !model.isDragging else {
            toolbar?.isHidden = true
            return
        }
        let toolbar = self.toolbar ?? makeToolbar()
        toolbar.isHidden = false
        let size = toolbar.fittingSize
        let x = min(max(rect.maxX - size.width, 8), bounds.width - size.width - 8)
        // Below the selection, else above it, else inside at the bottom.
        let y = if rect.maxY + size.height + 16 <= bounds.height { rect.maxY + 8 }
        else if rect.minY - size.height - 36 >= 0 { rect.minY - size.height - 36 }
        else { rect.maxY - size.height - 12 }
        toolbar.frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    private func makeToolbar() -> NSHostingView<ScreenshotToolbar> {
        let view = NSHostingView(rootView: ScreenshotToolbar(editor: editor) { [weak self] in self?.onCommand($0) })
        addSubview(view)
        toolbar = view
        return view
    }
}

private extension Annotation {
    var isFreehand: Bool {
        switch shape {
        case .pen, .marker: true
        default: false
        }
    }
}
