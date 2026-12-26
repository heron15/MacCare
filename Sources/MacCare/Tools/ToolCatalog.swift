// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore

enum ToolID: String, CaseIterable, Identifiable, Codable {
    case clipboard, screenshot, textCapture, recorder, colorPicker, shelf, snippets, networkSpeed, quickSearch

    /// Quick Search is a part of Dev Tools.
    static let sidebar: [ToolID] = allCases.filter { $0 != .quickSearch }

    var id: Self { self }

    var title: String {
        switch self {
        case .clipboard: "Clipboard"
        case .screenshot: "Screenshot"
        case .textCapture: "Copy Text"
        case .recorder: "Screen Recorder"
        case .colorPicker: "Color Picker"
        case .shelf: "File Shelf"
        case .snippets: "Snippets"
        case .networkSpeed: "Network Speed"
        case .quickSearch: "Quick Search"
        }
    }

    var symbol: String {
        switch self {
        case .clipboard: "doc.on.clipboard"
        case .screenshot: "camera.viewfinder"
        case .textCapture: "text.viewfinder"
        case .recorder: "record.circle"
        case .colorPicker: "eyedropper"
        case .shelf: "tray.and.arrow.down"
        case .snippets: "text.badge.plus"
        case .networkSpeed: "arrow.up.arrow.down"
        case .quickSearch: "magnifyingglass"
        }
    }

    var summary: String {
        switch self {
        case .clipboard: "Keeps what you copy, so you can paste it again later. Stored only on this Mac."
        case .screenshot: "Capture an area or a whole screen, draw on it, then copy or save it."
        case .textCapture: "Select any part of the screen and copy the text in it, also from pictures and videos. Everything stays on this Mac."
        case .recorder: "Record a screen or an area with your voice, computer sound and camera."
        case .colorPicker: "Pick any color on screen and copy its code."
        case .shelf: "Shake a file while you drag it, and the shelf opens. Park files on it while you find where they should go."
        case .networkSpeed: "Shows download and upload speed in the menu bar. Click it to see which apps use the network."
        case .snippets: "Type a short word such as ;mail in any app, and it becomes the text you saved for it."
        case .quickSearch: "Press the shortcut anywhere and type a few letters to open an app, file, project or tool, find a copy, or work out a sum."
        }
    }

    var actions: [ToolAction] { ToolAction.allCases.filter { $0.tool == self } }

    /// The clipboard history stores personal data, snippets follow what is typed and the network speed takes space
    /// in the menu bar, so they only start when the user turns them on.
    var isOnByDefault: Bool { self != .clipboard && self != .networkSpeed && self != .snippets }
}

/// Everything that can be started from the menu bar or with a shortcut.
enum ToolAction: String, CaseIterable, Identifiable, Codable {
    case showClipboard, captureArea, captureScreen, copyText, toggleRecording, pickColor, toggleShelf, quickSearch

    var id: Self { self }

    var tool: ToolID {
        switch self {
        case .showClipboard: .clipboard
        case .captureArea, .captureScreen: .screenshot
        case .copyText: .textCapture
        case .toggleRecording: .recorder
        case .pickColor: .colorPicker
        case .toggleShelf: .shelf
        case .quickSearch: .quickSearch
        }
    }

    var title: String {
        switch self {
        case .showClipboard: "Clipboard history"
        case .captureArea: "Capture area"
        case .captureScreen: "Capture full screen"
        case .copyText: "Copy text from screen"
        case .toggleRecording: "Record screen"
        case .pickColor: "Pick color"
        case .toggleShelf: "File shelf"
        case .quickSearch: "Quick search"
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
        case .copyText: (17, "T")
        case .toggleRecording: (15, "R")
        case .pickColor: (8, "C")
        case .toggleShelf: (2, "D")
        case .quickSearch: (40, "K")
        }
        return Shortcut(keyCode: keyCode, modifiers: [.control, .option], keyLabel: label)
    }
}
