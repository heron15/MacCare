// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import Observation

/// Simulators, emulators and phones. Looks for them only while the page or the menu bar window is visible.
@MainActor
@Observable
final class DevicesStore {
    private(set) var list = DeviceList()
    private(set) var hasLoaded = false
    /// Devices with an action in progress.
    private(set) var busy: Set<Device.ID> = []
    private(set) var problems: [Device.ID: String] = [:]
    private(set) var apps: [Device.ID: [DeviceApp]] = [:]
    /// Links opened last, most recent first.
    private(set) var recentLinks: [String]
    /// The device whose log or files are open in a sheet.
    var logDevice: Device?
    var filesDevice: Device?
    /// Connecting an Android device over Wi-Fi.
    private(set) var isConnecting = false
    private(set) var connectionProblem: String?
    /// What the phone scans to pair, while that page is open.
    private(set) var pairingCode: PairingCode?

    private static let linksPreference = Preference(key: "devices.links", defaultValue: [String]())

    /// Phones paired here. They are connected again whenever they are in the same Wi-Fi.
    private static let pairedPreference = Preference(key: "devices.paired", defaultValue: Set<String>())

    @ObservationIgnored private var paired = pairedPreference.load()
    /// Phones the user disconnected. They stay that way until MacCare or the user connects again.
    @ObservationIgnored private var disconnected: Set<String> = []
    @ObservationIgnored private var isReconnecting = false
    @ObservationIgnored let service = DeviceService()
    @ObservationIgnored private let screenshotFolder: () -> String

    init(screenshotFolder: @escaping () -> String) {
        self.screenshotFolder = screenshotFolder
        recentLinks = Self.linksPreference.load()
    }

    var running: [Device] { list.devices.filter { $0.state != .off } }
    var stopped: [Device] { list.devices.filter { $0.state == .off } }

    func watch() async {
        while !Task.isCancelled {
            reconnectPhones()
            await refresh()
            try? await Task.sleep(for: .seconds(5), tolerance: .seconds(1))
        }
    }

    func refresh() async {
        let new = await service.list()
        guard !Task.isCancelled else { return }
        if new != list { list = new }
        hasLoaded = true
    }

    // MARK: - Actions

    func start(_ device: Device) async { await perform(on: device) { try await $0.start(device) } }
    func stop(_ device: Device) async { await perform(on: device) { try await $0.stop(device) } }

    func install(_ files: [URL], on device: Device) async {
        for file in files {
            await perform(on: device, done: "\(file.lastPathComponent) installed") { try await $0.install(file, on: device) }
        }
        apps[device.id] = nil
    }

    func open(_ link: String, on device: Device) async {
        await perform(on: device) { try await $0.open(link, on: device) }
        guard problems[device.id] == nil else { return }
        recentLinks = Array(([link] + recentLinks.filter { $0 != link }).prefix(8))
        Self.linksPreference.save(recentLinks)
    }

    func takeScreenshot(of device: Device) async {
        await perform(on: device) { [folder = screenshotFolder()] service in
            let data = try await service.screenshot(of: device)
            let time = Date.now.formatted(.verbatim("\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)).\(minute: .twoDigits).\(second: .twoDigits)", timeZone: .current, calendar: .current))
            let file = URL(fileURLWithPath: folder).appending(path: "\(device.name) \(time).png")
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            try data.write(to: file)
            Toast.shared.show("Screenshot saved", file: file)
        }
    }

    func setAppearance(_ appearance: DeviceAppearance, on device: Device) async {
        await perform(on: device) { try await $0.setAppearance(appearance, on: device) }
    }

    func loadApps(on device: Device) async {
        if let list = try? await service.apps(on: device) { apps[device.id] = list }
    }

    func clearData(of app: DeviceApp, on device: Device) async {
        await perform(on: device, done: "Data of \(app.name) cleared") { try await $0.clearData(of: app, on: device) }
    }

    func openDataFolder(of app: DeviceApp, on device: Device) async {
        await perform(on: device) { service in NSWorkspace.shared.open(try await service.dataFolder(of: app, on: device)) }
    }

    // MARK: - Android screen and network

    func mirror(_ device: Device, onlyOnce: Bool = false) async {
        await perform(on: device) { try await $0.mirror(device, onlyOnce: onlyOnce) }
    }

    /// Goes on beside the list, because a phone that just left the network takes a while to not answer.
    private func reconnectPhones() {
        let names = paired.subtracting(disconnected)
        guard !isReconnecting, !names.isEmpty else { return }
        isReconnecting = true
        Task {
            await service.connectPaired(names)
            isReconnecting = false
        }
    }

    func switchToWiFi(_ device: Device) async {
        await perform(on: device) { service in
            let address = try await service.switchToWiFi(device)
            Toast.shared.show("Connected over Wi-Fi at \(address). You can unplug the cable.")
        }
    }

    func disconnect(_ device: Device) async {
        if let name = device.pairedName { disconnected.insert(name) }
        await perform(on: device, done: "\(device.name) disconnected") { try await $0.disconnect(device) }
    }

    /// Returns true when the device is connected.
    func connect(_ address: String) async -> Bool {
        await connecting { try await $0.connect(address) }
    }

    /// Pairs with the code the phone shows. Returns true when the phone is connected too.
    func pair(_ address: String, code: String) async -> Bool {
        var name: String?
        guard await connecting({ name = try await $0.pair(address, code: code) }) else { return false }
        return await finishPairing(name)
    }

    /// Shows a code and waits for a phone to scan it. Returns true when the phone is connected.
    func pairByCode() async -> Bool {
        disconnected = []
        defer { pairingCode = nil }
        while !Task.isCancelled {
            let code = PairingCode()
            pairingCode = code
            do {
                while !Task.isCancelled {
                    if let phone = try await service.pair(with: code) {
                        connectionProblem = nil
                        return await finishPairing(phone.name)
                    }
                    try await Task.sleep(for: .seconds(1))
                }
            } catch is CancellationError {
                return false
            } catch {
                // A code works once, so the next round shows a new one.
                connectionProblem = error.localizedDescription
                try? await Task.sleep(for: .seconds(2))
            }
        }
        return false
    }

    /// After pairing, the phone announces itself under its own name and can be connected.
    private func finishPairing(_ name: String?) async -> Bool {
        if let name {
            paired.insert(name)
            disconnected.remove(name)
            Self.pairedPreference.save(paired)
        }
        isConnecting = true
        defer { isConnecting = false }
        for _ in 0..<10 where !Task.isCancelled {
            if let name { await service.connectPaired([name]) }
            await refresh()
            let phone = list.devices.first { $0.isWireless && $0.state == .ready && (name == nil || $0.pairedName == name) }
            if let phone {
                Toast.shared.show("\(phone.name) is connected. From now on it connects by itself.")
                return true
            }
            try? await Task.sleep(for: .seconds(1))
        }
        connectionProblem = "The phone is paired but did not connect. Turn Wireless debugging off and on again on the phone."
        return false
    }

    func clearConnectionProblem() { connectionProblem = nil }

    private func connecting(_ action: (DeviceService) async throws -> Void) async -> Bool {
        guard !isConnecting else { return false }
        isConnecting = true
        defer { isConnecting = false }
        connectionProblem = nil
        do {
            try await action(service)
            await refresh()
            return true
        } catch {
            connectionProblem = error.localizedDescription
            return false
        }
    }

    private func perform(on device: Device, done: String? = nil, _ action: (DeviceService) async throws -> Void) async {
        guard busy.insert(device.id).inserted else { return }
        defer { busy.remove(device.id) }
        problems[device.id] = nil
        do {
            try await action(service)
            if let done { Toast.shared.show(done) }
        } catch {
            problems[device.id] = error.localizedDescription
        }
        await refresh()
    }
}
