// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Controls Android emulators and phones with the Android SDK's `adb` and `emulator`.
struct AndroidClient: Sendable {
    typealias Run = @Sendable (_ executable: String, _ arguments: [String], _ timeout: TimeInterval) throws -> Data

    let adb: String?
    let emulator: String?
    var run: Run = { try CommandRunner.data($0, $1, timeout: $2) }

    init(adb: String?, emulator: String?) {
        self.adb = adb
        self.emulator = emulator
    }

    init(homeDirectory: String = NSHomeDirectory()) {
        let environment = ProcessInfo.processInfo.environment
        let folders = [environment["ANDROID_HOME"], environment["ANDROID_SDK_ROOT"], homeDirectory + "/Library/Android/sdk", "/opt/homebrew/share/android-commandlinetools"].compactMap(\.self)
        let isProgram = FileManager.default.isExecutableFile
        adb = (folders.map { $0 + "/platform-tools/adb" } + ["/opt/homebrew/bin/adb", "/usr/local/bin/adb"]).first(where: isProgram)
        emulator = folders.map { $0 + "/emulator/emulator" }.first(where: isProgram)
    }

    var isInstalled: Bool { adb != nil }

    // MARK: - Listing

    func devices() throws -> [Device] {
        guard let adb else { return [] }
        let connected = Self.parseDevices(String(decoding: try run(adb, ["devices", "-l"], 20), as: UTF8.self))
        let names = emulator.flatMap { try? run($0, ["-list-avds"], 20) }.map { Self.parseEmulatorNames(String(decoding: $0, as: UTF8.self)) } ?? []

        var running: [String: Connected] = [:]
        var phones: [Device] = []
        for device in connected {
            if device.serial.hasPrefix("emulator-") {
                if let name = emulatorName(device.serial) { running[name] = device }
            } else {
                phones.append(Device(
                    id: device.serial, name: device.model ?? device.serial, detail: "Android phone", kind: .phone,
                    state: device.isReady ? .ready : .unauthorized, serial: device.serial
                ))
            }
        }
        let emulators = Set(names).union(running.keys).map { name in
            let device = running[name]
            let state: Device.State = device == nil ? .off : device!.isReady && hasStarted(device!.serial) ? .ready : .starting
            return Device(id: name, name: name.replacingOccurrences(of: "_", with: " "), detail: "Android emulator", kind: .emulator, state: state, serial: device?.serial)
        }
        return phones + emulators.sorted { ($0.state == .off ? 1 : 0, $0.name) < ($1.state == .off ? 1 : 0, $1.name) }
    }

    struct Connected: Equatable {
        let serial: String
        let isReady: Bool
        let model: String?
    }

    static func parseDevices(_ text: String) -> [Connected] {
        text.split(separator: "\n").filter { !$0.hasPrefix("*") && !$0.hasPrefix("List of") }.compactMap { line in
            let fields = line.split(separator: " ", omittingEmptySubsequences: true)
            guard fields.count >= 2 else { return nil }
            let model = fields.first { $0.hasPrefix("model:") }.map { $0.dropFirst(6).replacingOccurrences(of: "_", with: " ") }
            return Connected(serial: String(fields[0]), isReady: fields[1] == "device", model: model)
        }
    }

    static func parseEmulatorNames(_ text: String) -> [String] {
        // Newer versions also print messages here, such as "INFO | Storing crashdata in".
        text.split(separator: "\n").map(String.init).filter { $0.wholeMatch(of: /[A-Za-z0-9._-]+/) != nil }
    }

    private func emulatorName(_ serial: String) -> String? {
        guard let output = try? shellTool(["-s", serial, "emu", "avd", "name"], timeout: 5) else { return nil }
        return output.split(whereSeparator: \.isNewline).first.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private func hasStarted(_ serial: String) -> Bool {
        (try? shell("getprop sys.boot_completed", on: serial, timeout: 5))?.trimmingCharacters(in: .whitespacesAndNewlines) == "1"
    }

    // MARK: - Actions

    /// The emulator goes on when MacCare quits, like one started from Android Studio.
    func start(_ name: String) throws {
        guard let emulator else { throw TextToolError("The Android emulator is not installed.") }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: emulator)
        process.arguments = ["-avd", name]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    func stop(_ serial: String) throws { _ = try shellTool(["-s", serial, "emu", "kill"], timeout: 30) }

    func install(_ path: String, on serial: String) throws {
        let output = try shellTool(["-s", serial, "install", "-r", path], timeout: 300)
        try Self.check(output)
    }

    func open(_ url: String, on serial: String) throws {
        try Self.check(shell("am start -a android.intent.action.VIEW -d \(Self.quoted(url))", on: serial))
    }

    func screenshot(of serial: String) throws -> Data {
        guard let adb else { throw TextToolError("The Android tools are not installed.") }
        return try run(adb, ["-s", serial, "exec-out", "screencap", "-p"], 30)
    }

    func setAppearance(_ appearance: DeviceAppearance, on serial: String) throws {
        try Self.check(shell("cmd uimode night \(appearance == .dark ? "yes" : "no")", on: serial))
    }

    func apps(on serial: String) throws -> [DeviceApp] {
        try shell("pm list packages -3", on: serial).split(whereSeparator: \.isNewline)
            .compactMap { $0.hasPrefix("package:") ? String($0.dropFirst(8)) : nil }
            .sorted().map { DeviceApp(id: $0, name: $0) }
    }

    func clearData(of app: String, on serial: String) throws {
        try Self.check(shell("pm clear \(Self.quoted(app))", on: serial))
    }

    // MARK: - Screen, network and files

    /// Shows and controls the device in a window, with the free tool scrcpy. It goes on when MacCare quits.
    /// `onlyOnce` does nothing when such a window is already open.
    func mirror(_ serial: String, onlyOnce: Bool = false) throws {
        guard let adb else { throw TextToolError("The Android tools are not installed.") }
        guard let scrcpy = InstalledTool.path(of: "scrcpy") else { throw TextToolError("Showing the screen needs scrcpy. Install it with: brew install scrcpy") }
        if onlyOnce {
            let pattern = "scrcpy --serial " + NSRegularExpression.escapedPattern(for: serial) + "$"
            if (try? CommandRunner.run("/usr/bin/pgrep", ["-f", "--", pattern], timeout: 5)) != nil { return }
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: scrcpy)
        process.arguments = ["--serial", serial]
        // scrcpy finds its own copy of adb through these.
        process.environment = ProcessInfo.processInfo.environment.merging(["ADB": adb, "PATH": InstalledTool.searchPath]) { $1 }
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    /// Makes a phone on a cable reachable over Wi-Fi and connects to it. Returns its address.
    func switchToWiFi(_ serial: String) throws -> String {
        guard let address = Self.wifiAddress(in: try shell("ip -f inet addr show wlan0", on: serial)) else {
            throw TextToolError("The phone is not in a Wi-Fi network.")
        }
        _ = try shellTool(["-s", serial, "tcpip", "5555"], timeout: 30)
        // The phone restarts its debugging service, which takes a moment.
        var problem: Error = TextToolError("The phone did not answer over Wi-Fi.")
        for _ in 0..<5 {
            Thread.sleep(forTimeInterval: 1)
            do {
                try connect(address + ":5555")
                return address + ":5555"
            } catch {
                problem = error
            }
        }
        throw problem
    }

    static func wifiAddress(in output: String) -> String? {
        output.firstMatch(of: /inet (\d{1,3}(?:\.\d{1,3}){3})\//).map { String($0.output.1) }
    }

    /// `address` is `192.168.0.5:5555`. Without a port, 5555 is used.
    func connect(_ address: String) throws {
        let output = try shellTool(["connect", try Self.endpoint(address, defaultPort: 5555)], timeout: 20)
        guard output.contains("connected to") else { throw TextToolError(Self.firstLine(output, or: "The device did not answer.")) }
    }

    /// Android 11 and later: the address and the six digits shown under Wireless debugging, Pair device with pairing code.
    /// Returns the name under which the phone announces itself from now on.
    func pair(_ address: String, code: String) throws -> String? {
        guard code.wholeMatch(of: /\d{6}/) != nil else { throw TextToolError("The pairing code has six digits.") }
        guard address.contains(":") else { throw TextToolError("Enter the address with its port, as the phone shows it.") }
        return try pair(address, secret: code)
    }

    private func pair(_ address: String, secret: String) throws -> String? {
        let output = try shellTool(["pair", try Self.endpoint(address, defaultPort: 0), secret], timeout: 30)
        guard output.contains("Successfully paired") else { throw TextToolError(Self.firstLine(output, or: "Pairing failed. Check the address and the code.")) }
        return Self.pairedName(in: output)
    }

    /// `Successfully paired to 192.168.0.5:37123 [guid=adb-R58N123-aBcDeF]`
    static func pairedName(in output: String) -> String? {
        output.firstMatch(of: /\[guid=([A-Za-z0-9._-]+)\]/).map { String($0.output.1) }
    }

    /// Android phones with Wireless debugging on announce themselves in the network.
    func wirelessServices() throws -> [WirelessService] {
        WirelessService.parse(try shellTool(["mdns", "services"], timeout: 10))
    }

    /// Pairs with the phone that scanned the code. Nil while no phone has.
    func pair(with code: PairingCode) throws -> PairedPhone? {
        guard let phone = try wirelessServices().first(where: { $0.isPairing && $0.name == code.name }) else { return nil }
        return PairedPhone(name: try pair(phone.address, secret: code.password))
    }

    /// Connects the phones with these names that are in the network and not connected yet.
    /// `adb` often does this by itself, but not after a connection broke.
    func connectPaired(_ names: Set<String>) throws {
        guard !names.isEmpty else { return }
        let waiting = try wirelessServices().filter { $0.isConnecting && names.contains($0.name) }
        guard !waiting.isEmpty else { return }
        let connected = Self.parseDevices(try shellTool(["devices", "-l"], timeout: 20)).map(\.serial)
        for phone in waiting where !connected.contains(where: { $0 == phone.address || WirelessService.name(inSerial: $0) == phone.name }) {
            // By name, so it is the same device `adb` would add itself and never shows up twice.
            _ = try? shellTool(["connect", "\(phone.name).\(WirelessService.connectType)._tcp"], timeout: 10)
        }
    }

    func disconnect(_ serial: String) throws { _ = try shellTool(["disconnect", serial], timeout: 20) }

    /// Only an address with numbers, letters, dots and a port, so nothing else reaches the tool.
    static func endpoint(_ address: String, defaultPort: Int) throws -> String {
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let match = address.wholeMatch(of: /([A-Za-z0-9][A-Za-z0-9.-]*)(?::(\d{1,5}))?/) else {
            throw TextToolError("Enter an address such as 192.168.0.5:5555.")
        }
        return "\(match.output.1):\(match.output.2.map(String.init) ?? String(defaultPort))"
    }

    private static func firstLine(_ output: String, or fallback: String) -> String {
        output.split(whereSeparator: \.isNewline).first.map { String($0.prefix(300)) } ?? fallback
    }

    func files(in folder: String, on serial: String) throws -> [DeviceFile] {
        guard DeviceStorage.isInside(folder) else { throw TextToolError("This folder cannot be opened.") }
        // The slash at the end opens the folder a link points to.
        let output = try shell("ls -lA \(Self.quoted(folder + "/"))", on: serial)
        if let problem = output.split(whereSeparator: \.isNewline).first(where: { $0.hasPrefix("ls:") }) { throw TextToolError(String(problem.prefix(300))) }
        return DeviceStorage.parse(output)
    }

    func push(_ file: String, to folder: String, on serial: String) throws {
        guard DeviceStorage.isInside(folder) else { throw TextToolError("This folder cannot be used.") }
        _ = try shellTool(["-s", serial, "push", file, folder + "/"], timeout: 1800)
    }

    func pull(_ path: String, to target: String, on serial: String) throws {
        guard DeviceStorage.isInside(path), path != DeviceStorage.root else { throw TextToolError("This file cannot be saved.") }
        _ = try shellTool(["-s", serial, "pull", path, target], timeout: 1800)
    }

    /// What `adb` must be asked for the log. With an app, only lines of its process are shown.
    func logCommand(of serial: String, app: String?) throws -> (executable: String, arguments: [String]) {
        guard let adb else { throw TextToolError("The Android tools are not installed.") }
        var arguments = ["-s", serial, "logcat", "-v", "threadtime", "-T", "300"]
        if let app {
            let process = try shell("pidof -s \(Self.quoted(app))", on: serial, timeout: 10).trimmingCharacters(in: .whitespacesAndNewlines)
            guard process.wholeMatch(of: /\d+/) != nil else { throw TextToolError("\(app) is not running. Open the app on the device, then start the log again.") }
            arguments += ["--pid", process]
        }
        return (adb, arguments)
    }

    // MARK: - Helpers

    private func shell(_ command: String, on serial: String, timeout: TimeInterval = 30) throws -> String {
        try shellTool(["-s", serial, "shell", command], timeout: timeout)
    }

    private func shellTool(_ arguments: [String], timeout: TimeInterval) throws -> String {
        guard let adb else { throw TextToolError("The Android tools are not installed.") }
        return String(decoding: try run(adb, arguments, timeout), as: UTF8.self)
    }

    /// Several Android commands report problems only in their text.
    static func check(_ output: String) throws {
        let problem = output.split(whereSeparator: \.isNewline).first { line in
            ["Error", "Failure", "Failed", "Exception", "java.lang."].contains { line.hasPrefix($0) }
        }
        if let problem { throw TextToolError(String(problem.prefix(300))) }
    }

    /// The phone's own shell reads the command again, so text from the user must be one quoted word.
    static func quoted(_ text: String) -> String { "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'" }
}
