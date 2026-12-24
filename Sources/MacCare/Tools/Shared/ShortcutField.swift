// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

/// Button that records the next key combination.
struct ShortcutField: View {
    let action: ToolAction
    @Environment(ToolsStore.self) private var tools
    @State private var isRecording = false

    var body: some View {
        HStack(spacing: Spacing.small) {
            if let problem = tools.problems[action] {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).help(problem)
            }
            Button {
                isRecording.toggle()
            } label: {
                Text(isRecording ? "Press keys…" : tools.shortcuts[action]?.displayText ?? "None").frame(minWidth: 84)
            }
            .background {
                if isRecording {
                    ShortcutListener { shortcut in
                        if let shortcut { tools.setShortcut(shortcut, for: action) }
                        isRecording = false
                    }
                }
            }
            .accessibilityLabel("Shortcut for \(action.title)")
            Button("Remove shortcut", systemImage: "xmark.circle.fill") { tools.setShortcut(nil, for: action) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .disabled(tools.shortcuts[action] == nil)
        }
        // Otherwise pressing a shortcut that is already in use would start its tool.
        .onChange(of: isRecording) { tools.pauseShortcuts(isRecording) }
        .onDisappear { if isRecording { tools.pauseShortcuts(false) } }
    }
}

/// Catches key presses while it exists. Reports nil when the user cancels with Escape.
private struct ShortcutListener: NSViewRepresentable {
    let onFinish: (Shortcut?) -> Void

    func makeNSView(context: Context) -> ListenerView { ListenerView(onFinish: onFinish) }
    func updateNSView(_ view: ListenerView, context: Context) {}
    static func dismantleNSView(_ view: ListenerView, coordinator: ()) { view.stop() }

    final class ListenerView: NSView {
        private var monitor: Any?

        init(onFinish: @escaping (Shortcut?) -> Void) {
            super.init(frame: .zero)
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                guard !event.isARepeat else { return nil }
                let shortcut = Shortcut(event)
                if event.keyCode == 53, shortcut.modifiers.isEmpty {
                    onFinish(nil)
                } else if shortcut.isAllowed {
                    onFinish(shortcut)
                } else {
                    NSSound.beep()
                }
                return nil
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Not used") }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}

extension Shortcut {
    init(_ event: NSEvent) {
        var modifiers: Modifiers = []
        if event.modifierFlags.contains(.command) { modifiers.insert(.command) }
        if event.modifierFlags.contains(.option) { modifiers.insert(.option) }
        if event.modifierFlags.contains(.control) { modifiers.insert(.control) }
        if event.modifierFlags.contains(.shift) { modifiers.insert(.shift) }
        self.init(keyCode: event.keyCode, modifiers: modifiers, keyLabel: Self.label(for: event))
    }

    private static func label(for event: NSEvent) -> String {
        if let name = specialKeys[event.keyCode] { return name }
        return event.characters(byApplyingModifiers: [])?.uppercased() ?? "Key \(event.keyCode)"
    }

    private static let specialKeys: [UInt16: String] = [
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 117: "⌦", 123: "←", 124: "→", 125: "↓", 126: "↑",
        115: "Home", 119: "End", 116: "Page Up", 121: "Page Down",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10",
        103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]
}
