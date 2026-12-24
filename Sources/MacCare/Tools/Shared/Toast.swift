import AppKit
import SwiftUI

/// Short message at the bottom of the screen, with an optional link to the saved file.
@MainActor
final class Toast {
    static let shared = Toast()
    private var panel: FloatingPanel?
    private var hiding: Task<Void, Never>?

    func show(_ text: String, symbol: String = "checkmark.circle.fill", file: URL? = nil) {
        hiding?.cancel()
        panel?.close()
        let panel = FloatingPanel(size: CGSize(width: 10, height: 10), isMovable: false)
        panel.setContent(ToastView(text: text, symbol: symbol, file: file) { [weak self] in self?.hide() })
        panel.setContentSize(panel.contentView?.fittingSize ?? .zero)
        let screen = NSScreen.underPointer.visibleFrame
        panel.setFrameOrigin(CGPoint(x: screen.midX - panel.frame.width / 2, y: screen.minY + 60))
        panel.orderFrontRegardless()
        self.panel = panel
        hiding = Task {
            try? await Task.sleep(for: .seconds(file == nil ? 2 : 6))
            if !Task.isCancelled { hide() }
        }
    }

    private func hide() {
        hiding?.cancel()
        panel?.close()
        panel = nil
    }
}

private struct ToastView: View {
    let text: String
    let symbol: String
    let file: URL?
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: Spacing.medium) {
            Label(text, systemImage: symbol).lineLimit(1)
            if let file {
                Button("Open") {
                    NSWorkspace.shared.open(file)
                    onClose()
                }
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([file])
                    onClose()
                }
            }
        }
        .padding(Spacing.medium)
        .panelBackground()
        .fixedSize()
    }
}
