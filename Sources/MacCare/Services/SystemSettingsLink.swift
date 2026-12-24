// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit

enum SystemSettingsLink: String {
    case fullDiskAccess = "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
    case screenRecording = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
    case accessibility = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
    case microphone = "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
    case camera = "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"
    case clipboard = "x-apple.systempreferences:com.apple.preference.security?Privacy_Pasteboard"
    case loginItems = "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"

    @MainActor
    func open() {
        guard let url = URL(string: rawValue) else { return }
        NSWorkspace.shared.open(url)
    }
}
