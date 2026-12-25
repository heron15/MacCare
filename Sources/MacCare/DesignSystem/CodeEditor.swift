// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import SwiftUI

/// Plain text field for code and data. Unlike `TextEditor`, it never changes what is typed, such as quotes and dashes,
/// and stays fast with large text.
struct CodeEditor: NSViewRepresentable {
    @Binding var text: String
    var isEditable = true
    /// Marked parts, in UTF-16 positions.
    var highlights: [NSRange] = []

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        guard let view = scrollView.documentView as? NSTextView else { return scrollView }
        view.delegate = context.coordinator
        view.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        view.textColor = .labelColor
        view.drawsBackground = false
        view.isRichText = false
        view.allowsUndo = true
        view.usesFindBar = true
        view.isIncrementalSearchingEnabled = true
        view.textContainerInset = NSSize(width: 4, height: 8)
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.isAutomaticDataDetectionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let view = scrollView.documentView as? NSTextView else { return }
        let coordinator = context.coordinator
        coordinator.text = $text
        view.isEditable = isEditable
        // Setting the text moves the cursor, so this only happens when it was changed from outside.
        if view.string != text {
            view.string = text
            coordinator.highlights = []
        }
        guard coordinator.highlights != highlights, let storage = view.textStorage else { return }
        coordinator.highlights = highlights
        let all = NSRange(location: 0, length: storage.length)
        storage.beginEditing()
        storage.removeAttribute(.backgroundColor, range: all)
        for range in highlights where NSMaxRange(range) <= storage.length {
            storage.addAttribute(.backgroundColor, value: NSColor.findHighlightColor.withAlphaComponent(0.45), range: range)
        }
        storage.endEditing()
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>?
        var highlights: [NSRange] = []

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            text?.wrappedValue = view.string
        }
    }
}

/// Editor with a title row, a frame and a hint while it is empty.
struct CodePane<Actions: View>: View {
    let title: String
    @Binding var text: String
    var hint = ""
    var isEditable = true
    var highlights: [NSRange] = []
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            HStack(spacing: Spacing.small) {
                Text(title).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                actions
            }
            .controlSize(.small)
            .frame(height: 22)
            CodeEditor(text: $text, isEditable: isEditable, highlights: highlights)
                .overlay(alignment: .topLeading) {
                    if text.isEmpty, !hint.isEmpty {
                        Text(hint).font(.system(size: 12, design: .monospaced)).foregroundStyle(.tertiary).padding(8).allowsHitTesting(false)
                    }
                }
                .background(.background.secondary, in: .rect(cornerRadius: 8))
                .clipShape(.rect(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator.opacity(0.6)) }
                .accessibilityLabel(title)
        }
    }
}

/// Two parts side by side, or one above the other when the page is narrow.
struct AdaptivePair<First: View, Second: View>: View {
    @ViewBuilder let first: First
    @ViewBuilder let second: Second
    @State private var isNarrow = false

    var body: some View {
        let layout = isNarrow ? AnyLayout(VStackLayout(spacing: Spacing.medium)) : AnyLayout(HStackLayout(spacing: Spacing.medium))
        layout {
            first
            second
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: Bool.self) { $0.size.width < 640 } action: { isNarrow = $0 }
    }
}

struct CopyButton: View {
    var title = "Copy"
    let text: String
    @State private var isCopied = false

    var body: some View {
        Button(isCopied ? "Copied" : title, systemImage: isCopied ? "checkmark" : "doc.on.doc") {
            Pasteboard.copy(text)
            isCopied = true
        }
        .disabled(text.isEmpty)
        .task(id: isCopied) {
            guard isCopied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            isCopied = false
        }
    }
}

/// Explains a problem inside a page.
struct ProblemLabel: View {
    let text: String

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
        .font(.callout)
    }
}
