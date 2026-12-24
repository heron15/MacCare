// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import SwiftUI

/// Full-colour logo, taken from the app icon.
struct LogoView: View {
    var size: CGFloat = 24

    var body: some View {
        Image(nsImage: NSApplication.shared.applicationIconImage)
            .resizable()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

extension NSImage {
    /// Single-colour logo for the menu bar. macOS tints it for light and dark menu bars.
    static let menuBarLogo: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(LogoMark.gauge(in: rect))
            context.fillPath()
            context.addPath(LogoMark.sparkle(in: rect))
            context.fillPath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "MacCare"
        return image
    }()
}
