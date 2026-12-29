// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Removes what macOS remembers about a permission of an earlier version of the app.
/// Versions before 1.4.2 had no certificate, so their entry still looks turned on in System Settings but does not count for this one.
public struct OldPermission: Sendable {
    public enum Service: String, Sendable, Codable, CaseIterable {
        case screenRecording = "ScreenCapture"
        case accessibility = "Accessibility"
    }

    let bundleID: String
    var run: @Sendable (_ arguments: [String]) throws -> Void = { _ = try CommandRunner.run("/usr/bin/tccutil", $0, timeout: 5) }

    public init(bundleID: String) { self.bundleID = bundleID }

    init(bundleID: String, run: @escaping @Sendable (_ arguments: [String]) throws -> Void) {
        self.bundleID = bundleID
        self.run = run
    }

    /// Returns false when macOS refused. Only the entry of this app is removed.
    public func forget(_ service: Service) -> Bool {
        // Without an app, `tccutil` would reset the permission of every app on the Mac.
        guard bundleID.wholeMatch(of: /[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+/) != nil else { return false }
        return (try? run(["reset", service.rawValue, bundleID])) != nil
    }
}
