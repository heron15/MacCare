// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Carbon.HIToolbox
import MacCareCore

/// System-wide shortcuts. Carbon's hot keys are the only macOS API for this that needs no
/// permission and does not see any other key the user types.
@MainActor
final class HotKeyCenter {
    private static let signature: OSType = 0x4D43_5245 // "MCRE"

    private let onPress: (ToolAction) -> Void
    private var hotKeys: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?

    init(onPress: @escaping (ToolAction) -> Void) {
        self.onPress = onPress
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                MemoryLayout<EventHotKeyID>.size, nil, &id
            )
            let index = Int(id.id)
            nonisolated(unsafe) let center = context
            // Hot key events always arrive on the main thread.
            return MainActor.assumeIsolated {
                Unmanaged<HotKeyCenter>.fromOpaque(center).takeUnretainedValue().handle(index, signature: id.signature)
            }
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    /// Replaces all registered shortcuts. Returns the actions whose shortcut macOS refused.
    func register(_ shortcuts: [ToolAction: Shortcut]) -> Set<ToolAction> {
        hotKeys.forEach { UnregisterEventHotKey($0) }
        hotKeys = []
        var refused: Set<ToolAction> = []
        for (index, action) in ToolAction.allCases.enumerated() {
            guard let shortcut = shortcuts[action] else { continue }
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(
                UInt32(shortcut.keyCode), shortcut.modifiers.carbonFlags,
                EventHotKeyID(signature: Self.signature, id: UInt32(index)), GetApplicationEventTarget(), 0, &reference
            )
            if status == noErr, let reference { hotKeys.append(reference) } else { refused.insert(action) }
        }
        return refused
    }

    private func handle(_ index: Int, signature: OSType) -> OSStatus {
        guard signature == Self.signature, ToolAction.allCases.indices.contains(index) else { return OSStatus(eventNotHandledErr) }
        onPress(ToolAction.allCases[index])
        return noErr
    }
}

private extension Shortcut.Modifiers {
    var carbonFlags: UInt32 {
        var flags = 0
        if contains(.command) { flags |= cmdKey }
        if contains(.option) { flags |= optionKey }
        if contains(.control) { flags |= controlKey }
        if contains(.shift) { flags |= shiftKey }
        return UInt32(flags)
    }
}
