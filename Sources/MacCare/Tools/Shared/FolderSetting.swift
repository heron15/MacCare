// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import SwiftUI

/// Row to see and change where a tool saves its files.
struct FolderSetting: View {
    let title: String
    @Binding var path: String

    var body: some View {
        LabeledContent(title) {
            HStack {
                Text(Format.homeRelative(path)).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                Button("Change…") { if let url = FolderPicker.choose(startingAt: path) { path = url.path } }
            }
        }
    }
}

@MainActor
enum FolderPicker {
    static func choose(startingAt path: String? = nil, prompt: String = "Choose") -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = prompt
        if let path { panel.directoryURL = URL(fileURLWithPath: path) }
        NSApp.activate()
        return panel.runModal() == .OK ? panel.url : nil
    }
}
