// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

/// Page of one tool: switch, shortcuts, and its own settings.
struct ToolPage: View {
    let tool: ToolID
    @Environment(ToolsStore.self) private var tools
    /// Permissions of this tool that macOS has not given yet.
    @State private var missing: [Permission] = []

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { tools.enabled.contains(tool) }, set: { tools.setEnabled($0, tool: tool) })) {
                    Text(tool.title).font(.headline)
                    Text(tool.summary)
                }
                .toggleStyle(.switch)
                ForEach(missing, id: \.self) { PermissionNotice(permission: $0) }
            }
            if !tool.actions.isEmpty {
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
            }
            switch tool {
            case .clipboard: ClipboardSettingsSections()
            case .screenshot: ScreenshotSettingsSection()
            case .textCapture: TextCaptureSettingsSection()
            case .recorder: RecorderOptionsForm()
            case .colorPicker: RecentColorsSection()
            case .shelf: ShelfSettingsSection()
            case .snippets: SnippetSections()
            case .networkSpeed: NetworkSpeedSections()
            case .quickSearch: EmptyView()
            }
        }
        .formStyle(.grouped)
        .navigationTitle(tool.title)
        .task {
            // The user gives a permission in System Settings, which sends no notification. The page is always there to
            // look again, which a notice that is not shown could not do.
            while !Task.isCancelled {
                let new = tool.permissions.filter { !$0.isGranted }
                if new != missing { missing = new }
                try? await Task.sleep(for: .seconds(2), tolerance: .seconds(1))
            }
        }
        // A new page must not keep the state of the previous tool.
        .id(tool)
    }
}

private extension ToolID {
    var permissions: [Permission] {
        switch self {
        case .clipboard: [.clipboard, .accessibility]
        case .screenshot, .textCapture, .recorder: [.screenRecording]
        case .snippets: [.typing]
        case .colorPicker, .shelf, .networkSpeed, .quickSearch: []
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

private struct TextCaptureSettingsSection: View {
    @Environment(TextCaptureStore.self) private var texts

    var body: some View {
        @Bindable var texts = texts
        Section {
            LabeledContent("Languages", value: texts.readsBangla ? "English and Bangla" : "English")
            Toggle("Keep line breaks", isOn: $texts.settings.keepsLineBreaks)
        } footer: {
            Text("Clear text is read almost without mistakes. Very small text, handwriting and decorative fonts are less reliable, so check names and numbers.")
                .font(.caption)
                .foregroundStyle(.secondary)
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
            Toggle(isOn: $shelf.opensOnShake) {
                Text("Open when I shake a file")
                Text("Drag a file and move it quickly from side to side.")
            }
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

private struct NetworkSpeedSections: View {
    @Environment(NetworkSpeedStore.self) private var network
    @Environment(ToolsStore.self) private var tools

    var body: some View {
        @Bindable var network = network
        if tools.enabled.contains(.networkSpeed) {
            Section("Now") { NetworkSpeedSummary() }
        }
        Section {
            NetworkUnitPicker(unit: $network.unit)
            LabeledContent("Today") { NetworkTotals(total: network.today) }
        } footer: {
            Text("Counts everything this Mac sends and receives while Network Speed is on, also inside your home network. 1 MB/s is 8 Mbps.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
