// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import SwiftUI

/// Chooses the part of a screen to record, with buttons for every step.
final class AreaPickerView: SelectionView {
    var onRecord: () -> Void = {}

    override var hint: String { "Drag to select the area to record" }
    override var showsToolbarWithoutSelection: Bool { true }

    override func makeToolbar() -> NSView {
        NSHostingView(rootView: AreaPickerToolbar(
            onFullScreen: { [weak self] in
                self?.onBecameActive()
                self?.model.selectAll()
            },
            onCancel: { [weak self] in self?.onCancel() },
            onUse: { [weak self] in self?.onConfirm() },
            onRecord: { [weak self] in self?.onRecord() },
            state: toolbarState
        ))
    }

    private let toolbarState = AreaPickerToolbar.State()

    override func selectionDidChange() {
        toolbarState.hasSelection = model.rect != nil
        super.selectionDidChange()
    }
}

struct AreaPickerToolbar: View {
    @MainActor
    @Observable
    final class State {
        var hasSelection = false
    }

    let onFullScreen: () -> Void
    let onCancel: () -> Void
    let onUse: () -> Void
    let onRecord: () -> Void
    let state: State

    var body: some View {
        HStack(spacing: Spacing.small) {
            Button("Cancel", action: onCancel).help("Cancel (esc)")
            Button("Full Screen", action: onFullScreen).help("Select the whole screen (⌘A)")
            Divider().frame(height: 18).padding(.horizontal, 3)
            Button("Use This Area", systemImage: "checkmark", action: onUse)
                .help("Keep this area and go back to the options (return)")
                .disabled(!state.hasSelection)
            Button("Record", systemImage: "record.circle", action: onRecord)
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .help("Start recording this area now")
                .disabled(!state.hasSelection)
        }
        .labelStyle(.titleAndIcon)
        .controlSize(.large)
        .padding(Spacing.small)
        .panelBackground()
        .fixedSize()
    }
}
