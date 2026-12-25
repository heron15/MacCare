// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit

/// Presses keys for the user, such as ⌘V after an item was chosen. Needs the Accessibility permission.
@MainActor
enum Keyboard {
    /// Written into every key press made here, so MacCare can tell them from the user's typing.
    private static let ownMark: Int64 = 0x4D43_4B59

    static func press(_ key: CGKeyCode, flags: CGEventFlags = [], times: Int = 1) {
        let source = CGEventSource(stateID: .combinedSessionState)
        for _ in 0..<times {
            for isDown in [true, false] {
                let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: isDown)
                // Set even when empty, so a key the user still holds, such as Shift, does not change the press.
                event?.flags = flags
                event?.setIntegerValueField(.eventSourceUserData, value: ownMark)
                event?.post(tap: .cghidEventTap)
            }
        }
    }

    static func paste() { press(9, flags: .maskCommand) }
    static func deleteBackward(times: Int) { press(51, times: times) }

    static func isOwn(_ event: NSEvent) -> Bool {
        event.cgEvent?.getIntegerValueField(.eventSourceUserData) == ownMark
    }
}

/// Everything on the clipboard, kept for a moment so it can be put back.
@MainActor
struct PasteboardSnapshot {
    /// Above this the content is not kept. Copying it twice would cost more than losing it is worth.
    private static let largestSize = 50_000_000

    private let items: [[NSPasteboard.PasteboardType: Data]]

    init?(_ pasteboard: NSPasteboard) {
        var size = 0
        var items: [[NSPasteboard.PasteboardType: Data]] = []
        for item in pasteboard.pasteboardItems ?? [] {
            var content: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types where content[type] == nil {
                guard let data = item.data(forType: type) else { continue }
                size += data.count
                if size > Self.largestSize { return nil }
                content[type] = data
            }
            items.append(content)
        }
        self.items = items
    }

    func restore(to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        pasteboard.writeObjects(items.map { content in
            let item = NSPasteboardItem()
            for (type, data) in content { item.setData(data, forType: type) }
            return item
        })
    }
}
