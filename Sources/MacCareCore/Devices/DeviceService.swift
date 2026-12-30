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

    // MARK: - Log

    /// Starts reading the log. With an app, only its own lines are shown.
    public func log(of device: Device, app: DeviceApp?) -> DeviceLog {
        if device.isAndroid {
            DeviceLog(level: LogParser.androidLevel) { [android] in
                guard let serial = device.serial else { throw TextToolError("\(device.name) is not running.") }
                return try android.logCommand(of: serial, app: app?.id)
            }
        } else {
            DeviceLog(level: LogParser.appleLevel) { [simulators] in try simulators.logCommand(of: device.id, app: app) }
        }
    }

    // MARK: - Android screen and network

    public var canMirror: Bool { InstalledTool.path(of: "scrcpy") != nil }

    public func mirror(_ device: Device, onlyOnce: Bool = false) async throws {
        try await android(device) { try android.mirror($0, onlyOnce: onlyOnce) }
    }

    /// Returns the address the phone now answers on.
    public func switchToWiFi(_ device: Device) async throws -> String {
        try await android(device) { try android.switchToWiFi($0) }
    }

    public func connect(_ address: String) async throws {
        try await inBackground { try android.connect(address) }
    }

    /// Returns the name to pass to `connectPaired`.
    public func pair(_ address: String, code: String) async throws -> String? {
        try await inBackground { try android.pair(address, code: code) }
    }

    /// Nil while no phone has scanned the code.
    public func pair(with code: PairingCode) async throws -> PairedPhone? {
        try await inBackground { try android.pair(with: code) }
    }

    public func connectPaired(_ names: Set<String>) async {
        try? await inBackground { try android.connectPaired(names) }
    }

    public func disconnect(_ device: Device) async throws {
        try await android(device) { try android.disconnect($0) }
    }

    // MARK: - Files

    public func files(in folder: String, on device: Device) async throws -> [DeviceFile] {
        try await android(device) { try android.files(in: folder, on: $0) }
    }

    public func send(_ file: URL, to folder: String, on device: Device) async throws {
        try await android(device) { try android.push(file.path, to: folder, on: $0) }
    }

    /// Copies a file or folder of the device into a folder of this Mac, under a name that is still free.
    public func save(_ path: String, from device: Device, to folder: URL) async throws -> URL {
        try await android(device) { serial in
            let work = FileManager.default.temporaryDirectory.appending(path: "MacCare-\(UUID().uuidString)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: work) }
            let copy = work.appending(path: path.lastPathComponent)
            try android.pull(path, to: copy.path, on: serial)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return try NewFile.move(copy, named: path.lastPathComponent, in: folder)
        }
    }

    /// The folder of a simulator app on this Mac.
    public func dataFolder(of app: DeviceApp, on device: Device) async throws -> URL {
        guard !device.isAndroid else { throw TextToolError("Only simulators keep their files on this Mac.") }
        return try await inBackground { URL(fileURLWithPath: try simulators.dataFolder(of: app.id, on: device.id)) }
    }

    private func android<T: Sendable>(_ device: Device, _ action: @escaping @Sendable (_ serial: String) throws -> T) async throws -> T {
        try await inBackground {
            guard device.isAndroid, let serial = device.serial else { throw TextToolError("\(device.name) is not a running Android device.") }
            return try action(serial)
        }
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
