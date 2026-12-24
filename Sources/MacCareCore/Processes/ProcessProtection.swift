// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public enum ProcessProtection: Sendable, Equatable {
    case allowed
    case protected(reason: String)

    public var isProtected: Bool { self != .allowed }

    public var reason: String? {
        if case let .protected(reason) = self { reason } else { nil }
    }
}

/// Decides which processes may be stopped. Checked when listing and again before every signal.
struct ProcessProtectionPolicy: Sendable {
    let currentUserID: uid_t
    let ownPID: pid_t

    static let live = ProcessProtectionPolicy(currentUserID: getuid(), ownPID: getpid())

    func evaluate(pid: pid_t, userID: uid_t, path: String) -> ProcessProtection {
        if pid <= 1 { return .protected(reason: "This is the core of macOS.") }
        if pid == ownPID { return .protected(reason: "This is MacCare itself.") }
        if Self.isSystemPath(path) {
            return .protected(reason: "macOS needs this process. Stopping it could log you out or make your Mac unstable.")
        }
        if userID != currentUserID {
            return .protected(reason: "This process runs with administrator or system rights.")
        }
        return .allowed
    }

    static func isSystemPath(_ path: String) -> Bool {
        // Apple's user-facing apps, such as Safari and Music, are normal apps the user can quit.
        if isSystemApplication(path) { return false }
        return ["/System", "/usr/libexec", "/usr/sbin", "/sbin", "/Library/Apple"].contains { path.isPath(inside: $0) }
            || !path.hasPrefix("/")
    }

    private static func isSystemApplication(_ path: String) -> Bool {
        path.isPath(inside: "/System/Applications")
            || (path.isPath(inside: "/System/Volumes/Preboot/Cryptexes/App/System/Applications"))
            || path.isPath(inside: "/System/Cryptexes/App/System/Applications")
    }
}
