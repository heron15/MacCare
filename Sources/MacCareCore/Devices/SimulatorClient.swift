// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Controls iOS simulators with Xcode's `simctl`.
struct SimulatorClient: Sendable {
    typealias Run = @Sendable (_ arguments: [String], _ timeout: TimeInterval) throws -> Data

    let isInstalled: Bool
    let devicesFolder: String
    var run: Run = { try CommandRunner.data("/usr/bin/xcrun", ["simctl"] + $0, timeout: $1) }

    init(homeDirectory: String = NSHomeDirectory()) {
        devicesFolder = homeDirectory + "/Library/Developer/CoreSimulator/Devices"
        // Without Xcode, macOS would offer to install its tools each time `xcrun` is used.
        isInstalled = FileManager.default.fileExists(atPath: "/Library/Developer/PrivateFrameworks/CoreSimulator.framework")
    }

    func devices() throws -> [Device] {
        guard isInstalled else { return [] }
        return try Self.parseDevices(run(["list", "devices", "available", "--json"], 30))
    }

    static func parseDevices(_ data: Data) throws -> [Device] {
        struct List: Decodable {
            struct Entry: Decodable {
                let udid: String
                let name: String
                let state: String
            }
            let devices: [String: [Entry]]
        }
        return try JSONDecoder().decode(List.self, from: data).devices.flatMap { runtime, entries in
            entries.map { entry in
                let state: Device.State = switch entry.state {
                case "Booted": .ready
                case "Booting": .starting
                default: .off
                }
                return Device(id: entry.udid, name: entry.name, detail: systemName(runtime), kind: .simulator, state: state, serial: nil)
            }
        }
        .sorted { ($0.state == .off ? 1 : 0, $0.detail, $0.name) < ($1.state == .off ? 1 : 0, $1.detail, $1.name) }
    }

    /// `com.apple.CoreSimulator.SimRuntime.iOS-27-0` is iOS 27.0.
    static func systemName(_ runtime: String) -> String {
        let parts = (runtime.split(separator: ".").last ?? "").split(separator: "-")
        guard let system = parts.first else { return runtime }
        return "\(system) \(parts.dropFirst().joined(separator: "."))"
    }

    func start(_ id: String) throws {
        _ = try run(["boot", id], 120)
        // Without one of these apps the device runs, but has no window. Xcode 27 replaced Simulator with Device Hub.
        let simulator = ["-a", "Simulator", "--args", "-CurrentDeviceUDID", id]
        if (try? CommandRunner.run("/usr/bin/open", simulator)) == nil {
            _ = try CommandRunner.run("/usr/bin/open", ["devices://device/open?id=\(id)"])
        }
    }

    func stop(_ id: String) throws { _ = try run(["shutdown", id], 60) }
    func install(_ path: String, on id: String) throws { _ = try run(["install", id, path], 300) }
    func open(_ url: String, on id: String) throws { _ = try run(["openurl", id, url], 30) }
    func screenshot(of id: String) throws -> Data { try run(["io", id, "screenshot", "--type=png", "-"], 30) }

    func setAppearance(_ appearance: DeviceAppearance, on id: String) throws {
        _ = try run(["ui", id, "appearance", appearance == .dark ? "dark" : "light"], 30)
    }

    func apps(on id: String) throws -> [DeviceApp] { try Self.parseApps(run(["listapps", id], 30)) }

    static func parseApps(_ data: Data) throws -> [DeviceApp] {
        let list = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: [String: Any]] ?? [:]
        return list.filter { $0.value["ApplicationType"] as? String == "User" }
            .map { DeviceApp(id: $0.key, name: $0.value["CFBundleDisplayName"] as? String ?? $0.value["CFBundleName"] as? String ?? $0.key, process: $0.value["CFBundleExecutable"] as? String) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The folder where the app keeps its files, databases and settings.
    func dataFolder(of app: String, on id: String) throws -> String {
        let answer = String(decoding: try run(["get_app_container", id, app, "data"], 30), as: UTF8.self)
        let container = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isDataContainer(container, folder: "\(devicesFolder)/\(id)") else { throw TextToolError("The data folder of this app was not found.") }
        return container
    }

    /// What to run for the log. Without an app, every program on the simulator is shown.
    func logCommand(of id: String, app: DeviceApp?) throws -> (executable: String, arguments: [String]) {
        guard isInstalled else { throw TextToolError("Xcode is not installed.") }
        var arguments = ["simctl", "spawn", id, "log", "stream", "--style", "compact", "--level", "debug"]
        if let app {
            guard let process = app.process, process.wholeMatch(of: /[A-Za-z0-9 ._-]+/) != nil else { throw TextToolError("The log of this app cannot be filtered.") }
            arguments += ["--predicate", "process == \"\(process)\""]
        }
        return ("/usr/bin/xcrun", arguments)
    }

    /// Empties the app's own data folder, so it starts as if just installed. iOS keeps logins stored in the keychain.
    func clearData(of app: String, on id: String) throws {
        _ = try? run(["terminate", id, app], 30)
        let container = try dataFolder(of: app, on: id)
        let manager = FileManager.default
        for name in ["Documents", "Library", "tmp", "SystemData"] {
            let folder = container + "/" + name
            var isFolder: ObjCBool = false
            guard manager.fileExists(atPath: folder, isDirectory: &isFolder), isFolder.boolValue,
                  DeletionGuard.realPath(folder) == DeletionGuard.realPath(container).map({ $0 + "/" + name }) else { continue }
            for item in try manager.contentsOfDirectory(atPath: folder) { try manager.removeItem(atPath: folder + "/" + item) }
        }
        // iOS expects these two to exist.
        for name in ["Library/Preferences", "Library/Caches"] {
            try manager.createDirectory(atPath: container + "/" + name, withIntermediateDirectories: true)
        }
    }

    /// Only `<device>/data/Containers/Data/Application/<UUID>` may be emptied.
    static func isDataContainer(_ path: String, folder: String) -> Bool {
        let parent = folder + "/data/Containers/Data/Application"
        return path.deletingLastPathComponent == parent && UUID(uuidString: path.lastPathComponent) != nil
    }
}
