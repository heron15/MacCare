// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore

/// Notices when a snippet's shortcut is typed in another app.
/// Only the last few characters are remembered, in memory. macOS does not show it anything typed into a password field.
@MainActor
final class SnippetMonitor {
    /// What is needed from a key press, copied out so the event itself does not leave its callback.
    private struct Press: Sendable {
        let isKey: Bool
        let keyCode: UInt16
        let characters: String
        let hasCommandKey: Bool
        let isOwn: Bool
    }

    var snippets: [Snippet] = [] { didSet { matcher = SnippetMatcher(snippets: snippets) } }
    private var matcher = SnippetMatcher(snippets: [])
    private let onMatch: (Snippet) -> Void
    private var monitor: Any?

    init(onMatch: @escaping (Snippet) -> Void) {
        self.onMatch = onMatch
    }

    var isRunning: Bool { monitor != nil }

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            let press = MainActor.assumeIsolated {
                Press(
                    isKey: event.type == .keyDown, keyCode: event.keyCode, characters: event.type == .keyDown ? event.characters ?? "" : "",
                    hasCommandKey: !event.modifierFlags.isDisjoint(with: [.command, .control]), isOwn: Keyboard.isOwn(event)
                )
            }
            MainActor.assumeIsolated { self?.handle(press) }
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        matcher.reset()
    }

    private func handle(_ press: Press) {
        guard !press.isOwn, !matcher.isEmpty else { return }
        // After a click, a shortcut or an arrow key the cursor may be somewhere else.
        guard press.isKey, !press.hasCommandKey else { return matcher.reset() }
        switch press.keyCode {
        case 51: matcher.deleteLast()
        case 53, 115...126: matcher.reset()
        default:
            let typed = press.characters.filter { !$0.unicodeScalars.contains { $0.properties.generalCategory == .control || $0.properties.generalCategory == .privateUse } }
            guard !typed.isEmpty else { return matcher.reset() }
            if let snippet = matcher.type(String(typed)) { onMatch(snippet) }
        }
    }
}
