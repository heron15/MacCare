// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import Observation

@MainActor
@Observable
final class ColorPickerStore {
    private static let preference = Preference(key: "colorPicker.recent", defaultValue: [ColorValue]())
    private static let limit = 24

    private(set) var recent: [ColorValue]
    @ObservationIgnored private var isPicking = false
    @ObservationIgnored private var panel: FloatingPanel?

    init() {
        recent = Self.preference.load()
    }

    /// Shows the system magnifier. It needs no screen recording permission.
    func pick() {
        guard !isPicking else { return }
        isPicking = true
        closePanel()
        Task {
            defer { isPicking = false }
            guard let color = await NSColorSampler().sample(), let value = ColorValue(color) else { return }
            add(value)
            show(value)
        }
    }

    func show(_ color: ColorValue) {
        closePanel()
        let panel = FloatingPanel(size: CGSize(width: 320, height: 10))
        panel.setContent(ColorResultView(color: color, onPickAgain: { [weak self] in self?.pick() }, onClose: { [weak self] in self?.closePanel() }))
        panel.setContentSize(panel.contentView?.fittingSize ?? .zero)
        panel.onEscape = { [weak self] in self?.closePanel() }
        panel.moveNearPointer()
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel
    }

    func clearRecent() {
        recent = []
        Self.preference.save(recent)
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func add(_ color: ColorValue) {
        recent = Array(([color] + recent.filter { $0 != color }).prefix(Self.limit))
        Self.preference.save(recent)
    }

    private func closePanel() {
        panel?.close()
        panel = nil
    }
}
