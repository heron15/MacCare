// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import SwiftUI

/// Short message at the bottom of the screen, with optional buttons.
@MainActor
final class Toast {
    struct Action {
        let title: String
        let run: () -> Void
    }

    enum Icon {
        case symbol(String)
        case progress
    }

    static let shared = Toast()
    private var panel: FloatingPanel?
    private var hiding: Task<Void, Never>?

    /// Stays longer when there is something to click. Progress stays until the next message.
    func show(_ text: String, icon: Icon = .symbol("checkmark.circle.fill"), actions: [Action] = []) {
        hide()
        let panel = FloatingPanel(size: CGSize(width: 10, height: 10), isMovable: false)
        panel.setContent(ToastView(text: text, icon: icon, actions: actions) { [weak self] in self?.hide() })
        panel.setContentSize(panel.contentView?.fittingSize ?? .zero)
        let screen = NSScreen.underPointer.visibleFrame
        panel.setFrameOrigin(CGPoint(x: screen.midX - panel.frame.width / 2, y: screen.minY + 60))
        panel.orderFrontRegardless()
        self.panel = panel
        if case .progress = icon { return }
        hiding = Task {
            try? await Task.sleep(for: .seconds(actions.isEmpty ? 2 : 6))
            if !Task.isCancelled { hide() }
        }
    }

    func show(_ text: String, file: URL) {
        show(text, actions: [
            Action(title: "Open") { NSWorkspace.shared.open(file) },
            Action(title: "Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) },
        ])
    }

    func hide() {
        hiding?.cancel()
        panel?.close()
        panel = nil
    }
}

private struct ToastView: View {
    let text: String
    let icon: Toast.Icon
    let actions: [Toast.Action]
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: Spacing.medium) {
            Label {
                Text(text).lineLimit(1)
            } icon: {
                switch icon {
                case let .symbol(name): Image(systemName: name)
                case .progress: ProgressView().controlSize(.small)
                }
            }
            ForEach(actions, id: \.title) { action in
                Button(action.title) {
                    action.run()
                    onClose()
                }
            }
        }
        .padding(Spacing.medium)
        .panelBackground()
        .fixedSize()
    }
}
