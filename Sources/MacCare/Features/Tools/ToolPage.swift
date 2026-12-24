import MacCareCore
import SwiftUI

/// Page of one tool: switch, shortcuts, and its own settings.
struct ToolPage: View {
    let tool: ToolID
    @Environment(ToolsStore.self) private var tools

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { tools.enabled.contains(tool) }, set: { tools.setEnabled($0, tool: tool) })) {
                    Text(tool.title).font(.headline)
                    Text(tool.summary)
                }
                .toggleStyle(.switch)
                ForEach(tool.permissions, id: \.self) { PermissionNotice(permission: $0) }
            }
            Section("Shortcuts") {
                ForEach(tool.actions) { action in
                    LabeledContent(action.title) {
                        HStack {
                            ShortcutField(action: action)
                            Button("Open") { tools.perform(action) }
                        }
                    }
                }
            }
            .disabled(!tools.enabled.contains(tool))
            switch tool {
            case .clipboard: ClipboardSettingsSections()
            case .screenshot: ScreenshotSettingsSection()
            case .recorder: RecorderOptionsForm()
            case .colorPicker: RecentColorsSection()
            case .shelf: ShelfSettingsSection()
            }
        }
        .formStyle(.grouped)
        .navigationTitle(tool.title)
        // A new page must not keep the state of the previous tool.
        .id(tool)
    }
}

private extension ToolID {
    var permissions: [Permission] {
        switch self {
        case .clipboard: [.clipboard, .accessibility]
        case .screenshot, .recorder: [.screenRecording]
        case .colorPicker, .shelf: []
        }
    }
}

private struct ScreenshotSettingsSection: View {
    @Environment(ScreenshotStore.self) private var screenshots

    var body: some View {
        @Bindable var screenshots = screenshots
        Section("Files") {
            FolderSetting(title: "Save in", path: $screenshots.settings.folder)
            Toggle("Also save a file when I copy a screenshot", isOn: $screenshots.settings.savesOnCopy)
        }
    }
}

private struct RecentColorsSection: View {
    @Environment(ColorPickerStore.self) private var colors

    var body: some View {
        Section {
            if colors.recent.isEmpty {
                Text("Colors you pick appear here.").foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 36))], spacing: Spacing.small) {
                    ForEach(colors.recent) { color in
                        Button { colors.show(color) } label: { ColorSwatch(color: color) }.buttonStyle(.plain).help(color.hex)
                    }
                }
                Button("Clear") { colors.clearRecent() }
            }
        } header: {
            Text("Recent colors")
        }
    }
}

private struct ShelfSettingsSection: View {
    @Environment(ShelfStore.self) private var shelf

    var body: some View {
        @Bindable var shelf = shelf
        Section {
            Picker("When dragged out", selection: $shelf.mode) {
                Text("Move files").tag(TransferMode.move)
                Text("Copy files").tag(TransferMode.copy)
            }
            LabeledContent("On the shelf", value: shelf.files.count.formatted())
        } footer: {
            Text("Dragging to another disk copies the file, as Finder always does. Use “Move All to…” on the shelf to move it.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
