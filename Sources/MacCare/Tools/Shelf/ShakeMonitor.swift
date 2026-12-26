// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore

/// Notices when the user shakes a file they are dragging in another app, such as Finder.
/// Runs only while a mouse button is held down, and needs no permission. Never reads what is dragged, only its type.
@MainActor
final class ShakeMonitor {
    private let onShake: () -> Void
    private let onEnd: () -> Void
    private let pasteboard = NSPasteboard(name: .drag)
    private var monitor: Any?
    private var detector = ShakeDetector()
    /// Changes when a drag starts. The pasteboard keeps the files of the last drag, so its content alone proves nothing.
    private var countAtPress: Int?

    init(onShake: @escaping () -> Void, onEnd: @escaping () -> Void) {
        self.onShake = onShake
        self.onEnd = onEnd
    }

    func setRunning(_ isRunning: Bool) {
        if isRunning, monitor == nil {
            monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
                MainActor.assumeIsolated { self?.handle(event) }
            }
        } else if !isRunning, let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
            countAtPress = nil
        }
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            detector = ShakeDetector()
            countAtPress = pasteboard.changeCount
        case .leftMouseDragged:
            // Without a window the location is on the screen.
            guard let countAtPress, detector.add(event.locationInWindow, at: event.timestamp),
                  pasteboard.changeCount != countAtPress, pasteboard.types?.contains(.fileURL) == true else { return }
            onShake()
        default:
            countAtPress = nil
            onEnd()
        }
    }
}
