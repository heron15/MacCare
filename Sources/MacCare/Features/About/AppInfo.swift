// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit

/// Facts about the app and its developer, shown on the About page.
enum AppInfo {
    static let name = "MacCare"
    static let summary = "See what your Mac is doing, free up storage safely, and keep everyday tools one shortcut away."
    static let copyright = "© 2026 \(Developer.name)"

    /// Nil when MacCare runs without its app bundle, as with `swift run`.
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String

    /// Where new versions are published, as `owner/name` on GitHub.
    static let repository = "heron15/MacCare"
    /// Public half of the key that signs every release. A download with another signature is never installed.
    /// The private half stays with the developer, see `scripts/update-key.swift`.
    static let updateKey = "gPUOS/e9jg0zJhrZBuB/R20vDXogMqnXxC1qPYsJnBE="

    static let project = URL(string: "https://github.com/\(repository)")!
    static let changelog = project.appending(path: "blob/main/CHANGELOG.md")
    static let issues = project.appending(path: "issues")
    static let license = project.appending(path: "blob/main/LICENSE")

    enum Developer {
        static let name = "Heronmoy Biswas"
        static let role = "Software Engineer · Flutter App Developer"
        static let about = "I build efficient, scalable apps for Android and iOS, and made MacCare to bring the tools I need on my Mac together in one place."
        static let gitHub = URL(string: "https://github.com/heron15")!
        static let linkedIn = URL(string: "https://www.linkedin.com/in/heronmoy15/")!

        @MainActor static let photo = Bundle.main.url(forResource: "Developer", withExtension: "jpg").flatMap(NSImage.init(contentsOf:))
    }
}
