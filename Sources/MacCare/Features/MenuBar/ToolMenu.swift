// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import SwiftUI

/// Buttons for all tools that are on.
struct ToolMenu: View {
    /// Closes the menu first, so it neither covers the screen nor appears in a screenshot.
    let onStart: (ToolAction) -> Void
    @Environment(ToolsStore.self) private var tools
    @Environment(RecorderStore.self) private var recorder

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Tools").font(.caption).foregroundStyle(.secondary)
            if tools.availableActions.isEmpty {
                Text("All tools are off. Turn them on in MacCare.").foregroundStyle(.secondary)
            }
            ForEach(tools.availableActions) { action in
                Button { onStart(action) } label: {
                    HStack {
                        Label(title(for: action), systemImage: action.symbol)
                        Spacer()
                        Text(tools.shortcuts[action]?.displayText ?? "").foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 3)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func title(for action: ToolAction) -> String {
        action == .toggleRecording && recorder.isActive ? "Stop recording" : action.title
    }
}
