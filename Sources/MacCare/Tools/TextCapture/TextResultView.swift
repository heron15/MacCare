// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import SwiftUI

/// The copied text, to correct it and copy it again.
struct TextResultView: View {
    @State var text: String
    let onCopy: (String) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: "Copied Text", onClose: onClose)
            Divider()
            TextEditor(text: $text)
                .font(.title3)
                .scrollContentBackground(.hidden)
                .padding(Spacing.small)
            Divider()
            HStack {
                Text("Check names and numbers.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Copy", systemImage: "doc.on.doc") { onCopy(text) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .help("Copy the corrected text (⌘↩)")
                    .disabled(text.isEmpty)
            }
            .padding(Spacing.medium)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .panelBackground()
    }
}
