import AppKit
import MacCareCore

/// Connects menu items and shortcuts to the tools.
@MainActor
final class ToolCoordinator {
    let tools = ToolsStore()
    let clipboard = ClipboardStore()
    let screenshots = ScreenshotStore()
    let recorder = RecorderStore()
    let colors = ColorPickerStore()
    let shelf = ShelfStore()
    private let clipboardPanel: ClipboardPanelController

    init() {
        clipboardPanel = ClipboardPanelController(store: clipboard)
    }

    /// Starts shortcuts and background work. Called once the app is running.
    func activate() {
        tools.activate { [weak self] in self?.perform($0) } onToggle: { [weak self] in self?.setActive($1, tool: $0) }
    }

    private func perform(_ action: ToolAction) {
        switch action {
        case .showClipboard: clipboardPanel.toggle()
        case .captureArea: Task { await screenshots.capture(.area) }
        case .captureScreen: Task { await screenshots.capture(.fullScreen) }
        case .toggleRecording: recorder.toggle()
        case .pickColor: colors.pick()
        case .toggleShelf: shelf.togglePanel()
        }
    }

    /// A tool that is turned off must not leave anything running or open.
    private func setActive(_ isOn: Bool, tool: ToolID) {
        switch tool {
        case .clipboard:
            clipboard.setRecording(isOn)
            if !isOn { clipboardPanel.close() }
        case .recorder:
            if !isOn {
                recorder.closeSetup()
                recorder.cancelCountdown()
                Task { await recorder.stop() }
            }
        case .shelf: if !isOn { shelf.closePanel() }
        case .screenshot, .colorPicker: break
        }
    }
}
