// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import Observation

/// Which tools are on and which shortcut starts them.
@MainActor
@Observable
final class ToolsStore {
    private static let enabledPreference = Preference(
        key: "tools.enabled", defaultValue: Set(ToolID.allCases.filter(\.isOnByDefault))
    )
    private static let shortcutPreference = Preference(
        key: "tools.shortcuts", defaultValue: Dictionary(uniqueKeysWithValues: ToolAction.allCases.map { ($0, $0.defaultShortcut) })
    )

    /// Tools that were already there at the last launch.
    private static let knownPreference = Preference<Set<ToolID>>(
        key: "tools.known", defaultValue: [.clipboard, .screenshot, .recorder, .colorPicker, .shelf, .networkSpeed]
    )

    private(set) var enabled: Set<ToolID>
    private(set) var shortcuts: [ToolAction: Shortcut]
    /// Why a shortcut does not work.
    private(set) var problems: [ToolAction: String] = [:]

    @ObservationIgnored private var hotKeys: HotKeyCenter?
    @ObservationIgnored private var onAction: (ToolAction) -> Void = { _ in }
    @ObservationIgnored private var onToggle: (ToolID, Bool) -> Void = { _, _ in }

    init() {
        enabled = Self.enabledPreference.load()
        shortcuts = Self.shortcutPreference.load()
        addNewTools()
    }

    /// The saved settings do not mention tools that came with an update, so they get their defaults once.
    private func addNewTools() {
        let new = Set(ToolID.allCases).subtracting(Self.knownPreference.load())
        guard !new.isEmpty else { return }
        enabled.formUnion(new.filter(\.isOnByDefault))
        for action in ToolAction.allCases where new.contains(action.tool) && !shortcuts.values.contains(action.defaultShortcut) {
            shortcuts[action] = action.defaultShortcut
        }
        Self.enabledPreference.save(enabled)
        Self.shortcutPreference.save(shortcuts)
        Self.knownPreference.save(Set(ToolID.allCases))
    }

    /// Connects the tools. `onToggle` is called right away for every tool that is on.
    func activate(onAction: @escaping (ToolAction) -> Void, onToggle: @escaping (ToolID, Bool) -> Void) {
        self.onAction = onAction
        self.onToggle = onToggle
        hotKeys = HotKeyCenter { [weak self] in self?.perform($0) }
        registerShortcuts()
        enabled.forEach { onToggle($0, true) }
    }

    var availableActions: [ToolAction] { ToolAction.allCases.filter { enabled.contains($0.tool) } }

    func perform(_ action: ToolAction) {
        if enabled.contains(action.tool) { onAction(action) }
    }

    func setEnabled(_ isOn: Bool, tool: ToolID) {
        guard enabled.contains(tool) != isOn else { return }
        if isOn { enabled.insert(tool) } else { enabled.remove(tool) }
        Self.enabledPreference.save(enabled)
        registerShortcuts()
        onToggle(tool, isOn)
    }

    /// A shortcut can only start one tool, so it is taken away from the action that had it.
    func setShortcut(_ shortcut: Shortcut?, for action: ToolAction) {
        if let shortcut {
            for other in shortcuts.filter({ $0.value == shortcut && $0.key != action }).keys { shortcuts[other] = nil }
        }
        shortcuts[action] = shortcut
        Self.shortcutPreference.save(shortcuts)
        registerShortcuts()
    }

    func pauseShortcuts(_ isPaused: Bool) {
        if isPaused { _ = hotKeys?.register([:]) } else { registerShortcuts() }
    }

    /// Only tools that are on take their shortcut. Others leave it free for other apps.
    private func registerShortcuts() {
        let refused = hotKeys?.register(shortcuts.filter { enabled.contains($0.key.tool) }) ?? []
        problems = Dictionary(uniqueKeysWithValues: refused.map { ($0, "Another app or macOS uses this shortcut. Choose a different one.") })
    }
}
