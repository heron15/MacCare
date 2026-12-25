// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit

/// Shows the main window from places outside SwiftUI, such as a floating panel.
@MainActor
enum MainWindow {
    static func show() {
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue == WindowID.main && ($0.isVisible || $0.isMiniaturized) }) {
            window.deminiaturize(nil)
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
        } else {
            // Opening the app again makes macOS bring its closed window back.
            NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}
