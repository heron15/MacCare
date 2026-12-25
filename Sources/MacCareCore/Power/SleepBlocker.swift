// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import IOKit.pwr_mgt

/// Asks macOS not to sleep on its own. Uses no processor time, and macOS drops the request if the app ends.
public final class SleepBlocker {
    private var assertion: IOPMAssertionID?

    public init() {}

    public var isActive: Bool { assertion != nil }

    /// `keepsDisplayOn` also stops the screen from turning off.
    @discardableResult
    public func start(keepsDisplayOn: Bool) -> Bool {
        stop()
        var id = IOPMAssertionID(0)
        let type = keepsDisplayOn ? kIOPMAssertionTypePreventUserIdleDisplaySleep : kIOPMAssertionTypePreventUserIdleSystemSleep
        let status = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "MacCare Keep Awake" as CFString, &id)
        guard status == kIOReturnSuccess else { return false }
        assertion = id
        return true
    }

    public func stop() {
        if let assertion { IOPMAssertionRelease(assertion) }
        assertion = nil
    }

    deinit { stop() }
}
