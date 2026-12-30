// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let environment = AppEnvironment()

    func applicationDidFinishLaunching(_ notification: Notification) {
        environment.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        environment.tools.network.save()
        // A public link or a log reader must not go on without the app.
        environment.dev.appShare.stop()
        environment.dev.tunnels.stopAll()
        ChildProcesses.shared.stopAll()
    }

    /// The menu bar and its tools keep working after the window is closed.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Quitting while recording would leave an unreadable video, so the file is completed first.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let recorder = environment.tools.recorder
        guard recorder.isActive else { return .terminateNow }
        Task {
            recorder.cancelCountdown()
            await recorder.stop()
            while recorder.isActive { try? await Task.sleep(for: .milliseconds(100)) }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
