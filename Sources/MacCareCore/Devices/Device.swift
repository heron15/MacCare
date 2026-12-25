// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

/// A simulator, emulator or connected Android phone.
public struct Device: Sendable, Equatable, Identifiable {
    public enum Kind: Sendable, Equatable { case simulator, emulator, phone }

    public enum State: Sendable, Equatable {
        case off, starting, ready
        /// The phone waits for the user to allow this Mac.
        case unauthorized
    }

    /// Simulator UDID, emulator name or phone serial number. Stays the same while the device starts.
    public let id: String
    public let name: String
    public let detail: String
    public let kind: Kind
    public let state: State
    /// How `adb` addresses a running Android device.
    let serial: String?

    public var isAndroid: Bool { kind != .simulator }
    /// Phones are switched on and off by hand.
    public var canStartAndStop: Bool { kind != .phone }
}

public struct DeviceApp: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
}

public enum DeviceAppearance: Sendable, CaseIterable { case light, dark }

public struct DeviceList: Sendable, Equatable {
    public var devices: [Device] = []
    public var hasXcode = false
    public var hasAndroidTools = false

    public init() {}
}
