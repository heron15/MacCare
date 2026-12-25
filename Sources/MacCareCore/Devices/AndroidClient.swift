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
