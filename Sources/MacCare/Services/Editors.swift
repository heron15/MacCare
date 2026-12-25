// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit

/// Code editors on this Mac that can open a project folder.
@MainActor
enum Editors {
    struct Editor: Identifiable {
        let id: String
        let name: String
        let url: URL
    }

    private static let known = [
        ("com.microsoft.VSCode", "VS Code"), ("com.todesktop.230313mzl4w4u92", "Cursor"), ("com.exafunction.windsurf", "Windsurf"), ("dev.zed.Zed", "Zed"),
        ("com.google.android.studio", "Android Studio"), ("com.apple.dt.Xcode", "Xcode"), ("com.jetbrains.WebStorm", "WebStorm"),
        ("com.jetbrains.intellij", "IntelliJ IDEA"), ("com.jetbrains.PhpStorm", "PhpStorm"), ("com.jetbrains.pycharm", "PyCharm"), ("com.sublimetext.4", "Sublime Text"),
    ]

    static func installed() -> [Editor] {
        known.compactMap { id, name in
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { Editor(id: id, name: name, url: $0) }
        }
    }

    static func open(_ folder: String, in editor: Editor) {
        NSWorkspace.shared.open([URL(fileURLWithPath: folder)], withApplicationAt: editor.url, configuration: NSWorkspace.OpenConfiguration())
    }
}
