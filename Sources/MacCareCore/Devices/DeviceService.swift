// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// One way to use simulators, emulators and phones, whatever tool is behind them.
public struct DeviceService: Sendable {
    let simulators: SimulatorClient
    let android: AndroidClient

    public init() {
        simulators = SimulatorClient()
        android = AndroidClient()
    }

    /// A tool that fails does not hide the devices of the other one.
    public func list() async -> DeviceList {
        async let simulatorDevices = try? inBackground { try simulators.devices() }
        async let androidDevices = try? inBackground { try android.devices() }
        var list = DeviceList()
        list.devices = (await androidDevices ?? []) + (await simulatorDevices ?? [])
        list.hasXcode = simulators.isInstalled
        list.hasAndroidTools = android.isInstalled
        return list
    }

    public func start(_ device: Device) async throws {
        try await inBackground { device.isAndroid ? try android.start(device.id) : try simulators.start(device.id) }
    }

    public func stop(_ device: Device) async throws {
        try await perform(device, android: { try android.stop($0) }, simulator: { try simulators.stop($0) })
    }

    public func install(_ file: URL, on device: Device) async throws {
        guard file.pathExtension.lowercased() == installableExtension(for: device) else {
            throw TextToolError(device.isAndroid ? "Drop an .apk file here." : "Drop an .app made for the simulator here. An .ipa only works on a real iPhone.")
        }
        try await perform(device, android: { try android.install(file.path, on: $0) }, simulator: { try simulators.install(file.path, on: $0) })
    }

    public func installableExtension(for device: Device) -> String { device.isAndroid ? "apk" : "app" }

    public func open(_ link: String, on device: Device) async throws {
        let link = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard link.prefixMatch(of: /[A-Za-z][A-Za-z0-9+.-]*:/) != nil else {
            throw TextToolError("Enter a full link, such as myapp://profile/42 or https://example.com.")
        }
        do {
            try await perform(device, android: { try android.open(link, on: $0) }, simulator: { try simulators.open(link, on: $0) })
        } catch where Self.isUnknownLink(error.localizedDescription) {
            throw TextToolError("No app on this device opens such links.")
        }
    }

    /// How iOS and Android say that no installed app knows the link.
    static func isUnknownLink(_ message: String) -> Bool {
        message.contains("LSApplicationWorkspaceErrorDomain error 115") || message.contains("unable to resolve Intent")
    }

    public func screenshot(of device: Device) async throws -> Data {
        try await perform(device, android: { try android.screenshot(of: $0) }, simulator: { try simulators.screenshot(of: $0) })
    }

    public func setAppearance(_ appearance: DeviceAppearance, on device: Device) async throws {
        try await perform(device, android: { try android.setAppearance(appearance, on: $0) }, simulator: { try simulators.setAppearance(appearance, on: $0) })
    }

    public func apps(on device: Device) async throws -> [DeviceApp] {
        try await perform(device, android: { try android.apps(on: $0) }, simulator: { try simulators.apps(on: $0) })
    }

    public func clearData(of app: DeviceApp, on device: Device) async throws {
        try await perform(device, android: { try android.clearData(of: app.id, on: $0) }, simulator: { try simulators.clearData(of: app.id, on: $0) })
    }

    private func perform<T: Sendable>(
        _ device: Device, android: @escaping @Sendable (_ serial: String) throws -> T, simulator: @escaping @Sendable (_ id: String) throws -> T
    ) async throws -> T {
        try await inBackground {
            guard device.isAndroid else { return try simulator(device.id) }
            guard let serial = device.serial else { throw TextToolError("\(device.name) is not running.") }
            return try android(serial)
        }
    }
}
