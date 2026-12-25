// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

/// Shows a log that keeps growing. New lines are added at the end and old ones removed from the top,
/// without laying out the whole text again, so it stays fast with thousands of lines.
struct LogTextView: NSViewRepresentable {
    let lines: [LogLine]
    /// A new value means `lines` is another list, not the same one with more lines.
    let generation: Int

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        guard let view = scrollView.documentView as? NSTextView else { return scrollView }
        view.isEditable = false
        view.isRichText = false
        view.drawsBackground = false
        view.usesFindBar = true
        view.isIncrementalSearchingEnabled = true
        view.textContainerInset = NSSize(width: 4, height: 6)
        view.layoutManager?.allowsNonContiguousLayout = true
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let view = scrollView.documentView as? NSTextView, let storage = view.textStorage else { return }
        context.coordinator.show(lines, generation: generation, in: storage, of: view)
    }

    @MainActor
    final class Coordinator {
        private static let font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)

        private var generation = -1
        /// The lines in the view, with their length in the text.
        private var rendered: [(id: Int, length: Int)] = []

        func show(_ lines: [LogLine], generation: Int, in storage: NSTextStorage, of view: NSTextView) {
            let wasAtEnd = view.visibleRect.maxY >= view.bounds.maxY - 40
            storage.beginEditing()
            if generation != self.generation {
                self.generation = generation
                rendered = []
                storage.setAttributedString(NSAttributedString())
            }
            // Lines that left the list are at the top.
            let firstID = lines.first?.id ?? .max
            let gone = rendered.prefix { $0.id < firstID }
            if !gone.isEmpty {
                storage.deleteCharacters(in: NSRange(location: 0, length: gone.reduce(0) { $0 + $1.length }))
                rendered.removeFirst(gone.count)
            }
            let lastID = rendered.last?.id ?? -1
            let start = lines.firstIndex { $0.id > lastID } ?? lines.endIndex
            if start < lines.endIndex {
                let added = NSMutableAttributedString()
                for line in lines[start...] {
                    let text = NSAttributedString(string: line.text + "\n", attributes: [.font: Self.font, .foregroundColor: line.level.color])
                    added.append(text)
                    rendered.append((line.id, text.length))
                }
                storage.append(added)
            }
            storage.endEditing()
            // Follows the newest line, unless the user scrolled up to read.
            if wasAtEnd { view.scrollToEndOfDocument(nil) }
        }
    }
}

private extension LogLevel {
    var color: NSColor {
        switch self {
        case .verbose: .tertiaryLabelColor
        case .debug: .secondaryLabelColor
        case .info: .labelColor
        case .warning: .systemOrange
        case .error: .systemRed
        }
    }
}
