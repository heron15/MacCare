// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore

/// A frozen screen where the text is taken as soon as the mouse button is released.
final class TextAreaView: SelectionView {
    private let image: CGImage

    init(image: CGImage, size: CGSize) {
        self.image = image
        super.init(size: size)
    }

    override var hint: String { "Drag over the text you want to copy. ⌘A for the whole screen. Esc to cancel." }

    /// The selected part at full resolution.
    var selectedImage: CGImage? {
        guard let rect = model.rect else { return nil }
        let scale = CGFloat(image.width) / bounds.width
        return image.cropping(to: rect.applying(CGAffineTransform(scaleX: scale, y: scale)).integral)
    }

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        if model.rect != nil { onConfirm() }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard super.performKeyEquivalent(with: event) else { return false }
        onConfirm()
        return true
    }
}
