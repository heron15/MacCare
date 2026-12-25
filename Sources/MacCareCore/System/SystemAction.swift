// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Small things macOS can do, offered in Quick Search. None of them loses any work.
public enum SystemAction: String, CaseIterable, Sendable {
    case sleepDisplay, screenSaver, hiddenFiles, restartFinder, restartDock

    public var title: String {
        switch self {
        case .sleepDisplay: "Turn the display off"
        case .screenSaver: "Start the screen saver"
        case .hiddenFiles: "Show or hide hidden files in Finder"
        case .restartFinder: "Restart Finder"
        case .restartDock: "Restart the Dock"
        }
    }

    public var symbol: String {
        switch self {
        case .sleepDisplay: "display"
        case .screenSaver: "sparkles.tv"
        case .hiddenFiles: "eye"
        case .restartFinder, .restartDock: "arrow.clockwise"
        }
    }

    public var keywords: String {
        switch self {
        case .sleepDisplay: "sleep screen lock monitor off"
        case .screenSaver: "lock screensaver"
        case .hiddenFiles: "dotfiles invisible toggle"
        case .restartFinder: "relaunch frozen desktop"
        case .restartDock: "relaunch frozen"
        }
    }

    /// Returns what to tell the user, if anything.
    public func perform() async -> String? {
        try? await inBackground { run() }
    }

    private func run() -> String? {
        switch self {
        case .sleepDisplay: _ = try? CommandRunner.run("/usr/bin/pmset", ["displaysleepnow"])
        case .screenSaver: _ = try? CommandRunner.run("/usr/bin/open", ["-a", "ScreenSaverEngine"])
        case .restartFinder: _ = try? CommandRunner.run("/usr/bin/killall", ["Finder"])
        case .restartDock: _ = try? CommandRunner.run("/usr/bin/killall", ["Dock"])
        case .hiddenFiles:
            let (key, finder) = ("AppleShowAllFiles" as CFString, "com.apple.finder" as CFString)
            let shows = !CFPreferencesGetAppBooleanValue(key, finder, nil)
            CFPreferencesSetAppValue(key, shows as CFBoolean, finder)
            CFPreferencesAppSynchronize(finder)
            // Finder only reads this when it starts. It reopens its windows by itself.
            _ = try? CommandRunner.run("/usr/bin/killall", ["Finder"])
            return shows ? "Finder shows hidden files" : "Finder hides hidden files"
        }
        return nil
    }
}
