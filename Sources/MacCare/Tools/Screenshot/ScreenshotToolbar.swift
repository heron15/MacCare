import MacCareCore
import SwiftUI

struct ScreenshotToolbar: View {
    @Bindable var editor: ScreenshotEditor
    let onCommand: (ScreenshotView.Command) -> Void

    var body: some View {
        HStack(spacing: 4) {
            toolButton(nil, title: "Move selection", symbol: "arrow.up.and.down.and.arrow.left.and.right")
            ForEach(DrawingTool.allCases) { toolButton($0, title: $0.title, symbol: $0.symbol) }
            divider
            ForEach(ScreenshotEditor.colors) { color in
                Button { editor.color = color } label: {
                    Circle()
                        .fill(Color(nsColor: NSColor(color)))
                        .frame(width: 16, height: 16)
                        .overlay { Circle().strokeBorder(editor.color == color ? Color.accentColor : .gray.opacity(0.5), lineWidth: editor.color == color ? 3 : 1) }
                }
                .accessibilityLabel("Color \(color.hex)")
            }
            Picker("Line width", selection: $editor.lineWidth) {
                Text("Thin").tag(ScreenshotEditor.lineWidths[0])
                Text("Medium").tag(ScreenshotEditor.lineWidths[1])
                Text("Thick").tag(ScreenshotEditor.lineWidths[2])
            }
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
            divider
            commandButton("Undo (⌘Z)", symbol: "arrow.uturn.backward") { editor.document.undo() }.disabled(!editor.document.canUndo)
            commandButton("Redo (⇧⌘Z)", symbol: "arrow.uturn.forward") { editor.document.redo() }.disabled(!editor.document.canRedo)
            divider
            commandButton("Cancel (esc)", symbol: "xmark") { onCommand(.cancel) }
            commandButton("Save (⌘S)", symbol: "square.and.arrow.down") { onCommand(.save) }
            commandButton("Copy (⌘C)", symbol: "doc.on.doc") { onCommand(.copy) }
        }
        .buttonStyle(.plain)
        .padding(6)
        .background(.regularMaterial, in: .rect(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(.separator) }
        .fixedSize()
    }

    private var divider: some View { Divider().frame(height: 18).padding(.horizontal, 3) }

    private func toolButton(_ tool: DrawingTool?, title: String, symbol: String) -> some View {
        Button { editor.tool = tool } label: {
            icon(symbol)
                .background(editor.tool == tool ? Color.accentColor : .clear, in: .rect(cornerRadius: 5))
                .foregroundStyle(editor.tool == tool ? .white : .primary)
        }
        .help(title)
        .accessibilityLabel(title)
    }

    private func commandButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { icon(symbol) }.help(title).accessibilityLabel(title)
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).frame(width: 26, height: 26).contentShape(.rect)
    }
}
