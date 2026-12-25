// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore

/// Connects menu items and shortcuts to the tools.
@MainActor
final class ToolCoordinator {
    let tools = ToolsStore()
    let clipboard = ClipboardStore()
    let screenshots = ScreenshotStore()
    let texts = TextCaptureStore()
    let recorder = RecorderStore()
    let colors = ColorPickerStore()
    let shelf = ShelfStore()
    let snippets = SnippetStore()
    let network = NetworkSpeedStore()
    private let clipboardPanel: ClipboardPanelController
    private let networkItem: NetworkStatusItem
    private var quickSearch: QuickSearchController?

    init() {
        clipboardPanel = ClipboardPanelController(store: clipboard)
        networkItem = NetworkStatusItem(store: network)
        snippets.onPasteboardChange = { [clipboard] in clipboard.skipCurrentContent() }
    }

    func connectSearch(_ sources: SearchSources) {
        quickSearch = QuickSearchController(sources: sources)
    }

    /// Pastes a saved copy into the app in front, as choosing it in the history does.
    func paste(_ item: ClipboardItem) { clipboardPanel.use(item) }

    /// Starts shortcuts and background work. Called once the app is running.
    func activate() {
        tools.activate { [weak self] in self?.perform($0) } onToggle: { [weak self] in self?.setActive($1, tool: $0) }
    }

    private func perform(_ action: ToolAction) {
        switch action {
        case .showClipboard: clipboardPanel.toggle()
        case .captureArea: Task { await screenshots.capture(.area) }
        case .captureScreen: Task { await screenshots.capture(.fullScreen) }
        case .copyText: Task { await texts.capture() }
        case .toggleRecording: recorder.toggle()
        case .pickColor: colors.pick()
        case .toggleShelf: shelf.togglePanel()
        case .quickSearch: quickSearch?.toggle()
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
        case .textCapture: if isOn { texts.prepareAfterUpdate() } else { texts.stop() }
        case .shelf: if !isOn { shelf.closePanel() }
        case .snippets: snippets.setActive(isOn)
        case .networkSpeed:
            networkItem.setVisible(isOn)
            network.setMeasuring(isOn)
        case .quickSearch: if !isOn { quickSearch?.close() }
        case .screenshot, .colorPicker: break
        }
    }
}
