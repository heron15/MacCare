// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import SwiftUI

/// Lets the menu bar and the tools go on without a window or Dock icon.
@MainActor
enum BackgroundMode {
    private static let explained = Preference(key: "background.explained", defaultValue: false)

    /// Closes the windows. Nothing else stops, also not a recording.
    static func enter() {
        // Floating panels have no title bar and stay open.
        for window in NSApp.windows where window.isVisible && window.styleMask.contains(.titled) { window.close() }
        NSApp.setActivationPolicy(.accessory)
        guard !explained.load() else { return }
        explained.save(true)
        Toast.shared.show("MacCare is still running in the menu bar", actions: [Toast.Action(title: "Quit Completely") { NSApp.terminate(nil) }])
    }

    /// Brings the Dock icon and the app menu back for a window.
    static func leave() {
        guard NSApp.activationPolicy() != .regular else { return }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }
}

/// ⌘Q goes to the background or quits, as chosen in Settings.
/// Shutting down, logging out and Quit in the Dock always quit.
struct QuitCommands: Commands {
    let settings: SettingsStore

    var body: some Commands {
        CommandGroup(replacing: .appTermination) { QuitMenuItems(settings: settings) }
    }
}

/// A view of its own, because commands do not follow changes in a store.
private struct QuitMenuItems: View {
    let settings: SettingsStore

    var body: some View {
        Button(settings.staysInMenuBar ? "Close to Menu Bar" : "Quit \(AppInfo.name)") {
            if settings.staysInMenuBar { BackgroundMode.enter() } else { NSApp.terminate(nil) }
        }
        .keyboardShortcut("q")
        if settings.staysInMenuBar {
            Button("Quit Completely") { NSApp.terminate(nil) }.keyboardShortcut("q", modifiers: [.command, .option])
        }
    }
}
