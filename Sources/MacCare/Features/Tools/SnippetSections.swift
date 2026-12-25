// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

struct SnippetSections: View {
    @Environment(SnippetStore.self) private var store
    @State private var edited: Snippet?

    var body: some View {
        Section {
            if let error = store.errorMessage { Label(error, systemImage: "exclamationmark.triangle") }
            if store.snippets.isEmpty {
                Text("No snippets yet. Add one for something you type often, such as your email address or a reply.").foregroundStyle(.secondary)
            }
            ForEach(store.snippets) { snippet in
                HStack(spacing: Spacing.medium) {
                    Text(snippet.shortcut).font(.body.monospaced()).padding(.horizontal, 6).padding(.vertical, 2).background(.quaternary, in: .rect(cornerRadius: 5))
                    Text(snippet.title).lineLimit(1).truncationMode(.tail).foregroundStyle(.secondary)
                    Spacer(minLength: Spacing.small)
                    Button("Edit", systemImage: "pencil") { edited = snippet }
                    Button("Delete", systemImage: "trash") { store.delete(snippet) }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
            }
            Button("Add Snippet…") { edited = Snippet(shortcut: "", text: "") }
        } header: {
            Text("Snippets")
        } footer: {
            Text(footer).font(.caption).foregroundStyle(.secondary)
        }
        .sheet(item: $edited) { SnippetEditor(snippet: $0) }
    }

    private var footer: String {
        let how = "Type a shortcut in any app and it is replaced right away. Snippets can also be found with Quick Search."
        let privacy = "MacCare remembers only the last few characters you typed, never saves them, and macOS hides password fields from it."
        return store.isOn && !store.isFollowingTyping ? "Waiting for the Accessibility permission. Until then, snippets only work from Quick Search. \(privacy)" : "\(how) \(privacy)"
    }
}

private struct SnippetEditor: View {
    @State var snippet: Snippet
    @Environment(SnippetStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Text(store.snippets.contains { $0.id == snippet.id } ? "Edit Snippet" : "New Snippet").font(.title3.weight(.semibold))
            LabeledContent("Shortcut") {
                TextField("Shortcut", text: $snippet.shortcut, prompt: Text(";mail")).font(.body.monospaced()).autocorrectionDisabled().labelsHidden()
            }
            Text("Start it with a sign such as ; so it never appears in a normal word.").font(.caption).foregroundStyle(.secondary)
            TextEditor(text: $snippet.text)
                .font(.body)
                .frame(minHeight: 150)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(.background, in: .rect(cornerRadius: 6))
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.separator) }
                .accessibilityLabel("Text")
            HStack {
                Text("Insert").font(.caption).foregroundStyle(.secondary)
                ForEach(SnippetText.placeholders, id: \.self) { placeholder in
                    Button(placeholder) { snippet.text += placeholder }.controlSize(.small).help(help(for: placeholder))
                }
            }
            HStack {
                if let problem, !snippet.shortcut.isEmpty { Label(problem, systemImage: "exclamationmark.circle").font(.callout).foregroundStyle(.secondary) }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { if store.save(snippet) { dismiss() } }.keyboardShortcut(.defaultAction).disabled(problem != nil)
            }
        }
        .padding(Spacing.large)
        .frame(width: 460)
    }

    private var problem: String? { store.problem(with: snippet) }

    private func help(for placeholder: String) -> String {
        switch placeholder {
        case "{date}": "Today's date"
        case "{time}": "The time right now"
        default: "The text on the clipboard"
        }
    }
}
