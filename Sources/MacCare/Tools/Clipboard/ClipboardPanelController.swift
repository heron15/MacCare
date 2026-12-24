// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import Observation
import SwiftUI

/// The history window that opens with the shortcut.
@MainActor
@Observable
final class ClipboardPanelController {
    var selectedID: ClipboardItem.ID?

    @ObservationIgnored private let store: ClipboardStore
    @ObservationIgnored private var panel: FloatingPanel?

    init(store: ClipboardStore) {
        self.store = store
    }

    func toggle() {
        if panel == nil { open() } else { close() }
    }

    func close() {
        guard let panel else { return }
        self.panel = nil
        panel.onResignKey = nil
        panel.close()
    }

    private func open() {
        store.search = ""
        store.reload()
        selectedID = store.items.first?.id
        let panel = FloatingPanel(size: CGSize(width: 380, height: 460), minimumSize: CGSize(width: 280, height: 260))
        panel.setContent(ClipboardPanelView().environment(store).environment(self))
        panel.onKeyDown = { [weak self] in self?.handle($0) ?? false }
        panel.onEscape = { [weak self] in self?.close() }
        panel.onResignKey = { [weak self] in self?.close() }
        panel.rememberFrame(key: "clipboard.frame")
        self.panel = panel
        panel.makeKeyAndOrderFront(nil)
    }

    func use(_ item: ClipboardItem) {
        let pastes = store.settings.pastesDirectly && Permission.accessibility.isGranted
        close()
        Task {
            guard await store.copy(item) else { return }
            if pastes {
                // Gives the previous window a moment to become key again.
                try? await Task.sleep(for: .milliseconds(80))
                Self.pressPaste()
            } else {
                Toast.shared.show("Copied. Press ⌘V to paste.")
            }
        }
    }

    // MARK: - Keyboard

    private func handle(_ event: NSEvent) -> Bool {
        let items = store.items
        let index = items.firstIndex { $0.id == selectedID }
        let hasCommand = event.modifierFlags.contains(.command)
        switch event.keyCode {
        case 125: selectedID = items[safe: (index ?? -1) + 1]?.id ?? selectedID
        case 126: selectedID = items[safe: (index ?? 0) - 1]?.id ?? selectedID
        case 36, 76: if let item = items[safe: index ?? 0] { use(item) }
        case 51 where hasCommand:
            guard let index else { return true }
            selectedID = (items[safe: index + 1] ?? items[safe: index - 1])?.id
            store.delete(items[index])
        default:
            guard hasCommand, let number = Int(event.charactersIgnoringModifiers ?? ""), (1...9).contains(number),
                  let item = items[safe: number - 1] else { return false }
            use(item)
        }
        return true
    }

    private static func pressPaste() {
        let source = CGEventSource(stateID: .combinedSessionState)
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: isDown)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
