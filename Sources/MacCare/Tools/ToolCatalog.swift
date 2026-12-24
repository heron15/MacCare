import MacCareCore

enum ToolID: String, CaseIterable, Identifiable, Codable {
    case clipboard, screenshot, recorder, colorPicker, shelf

    var id: Self { self }

    var title: String {
        switch self {
        case .clipboard: "Clipboard"
        case .screenshot: "Screenshot"
        case .recorder: "Screen Recorder"
        case .colorPicker: "Color Picker"
        case .shelf: "File Shelf"
        }
    }

    var symbol: String {
        switch self {
        case .clipboard: "doc.on.clipboard"
        case .screenshot: "camera.viewfinder"
        case .recorder: "record.circle"
        case .colorPicker: "eyedropper"
        case .shelf: "tray.and.arrow.down"
        }
    }

    var summary: String {
        switch self {
        case .clipboard: "Keeps what you copy, so you can paste it again later. Stored only on this Mac."
        case .screenshot: "Capture an area or a whole screen, draw on it, then copy or save it."
        case .recorder: "Record a screen or an area with your voice, computer sound and camera."
        case .colorPicker: "Pick any color on screen and copy its code."
        case .shelf: "Park files here while you find where they should go, then move or copy them."
        }
    }

    var actions: [ToolAction] { ToolAction.allCases.filter { $0.tool == self } }

    /// The clipboard history stores personal data, so it only starts when the user turns it on.
    var isOnByDefault: Bool { self != .clipboard }
}

/// Everything that can be started from the menu bar or with a shortcut.
enum ToolAction: String, CaseIterable, Identifiable, Codable {
    case showClipboard, captureArea, captureScreen, toggleRecording, pickColor, toggleShelf

    var id: Self { self }

    var tool: ToolID {
        switch self {
        case .showClipboard: .clipboard
        case .captureArea, .captureScreen: .screenshot
        case .toggleRecording: .recorder
        case .pickColor: .colorPicker
        case .toggleShelf: .shelf
        }
    }

    var title: String {
        switch self {
        case .showClipboard: "Clipboard history"
        case .captureArea: "Capture area"
        case .captureScreen: "Capture full screen"
        case .toggleRecording: "Record screen"
        case .pickColor: "Pick color"
        case .toggleShelf: "File shelf"
        }
    }

    var symbol: String {
        switch self {
        case .captureArea: "rectangle.dashed"
        case .captureScreen: "display"
        default: tool.symbol
        }
    }

    var defaultShortcut: Shortcut {
        let (keyCode, label): (UInt16, String) = switch self {
        case .showClipboard: (9, "V")
        case .captureArea: (1, "S")
        case .captureScreen: (3, "F")
        case .toggleRecording: (15, "R")
        case .pickColor: (8, "C")
        case .toggleShelf: (2, "D")
        }
        return Shortcut(keyCode: keyCode, modifiers: [.control, .option], keyLabel: label)
    }
}
