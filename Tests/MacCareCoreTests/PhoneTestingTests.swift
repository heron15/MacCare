// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import MacCareCore

struct WirelessPairingTests {
    private static let services = """
    List of discovered mdns services
    adb-R58N123-aBcDeF\t_adb-tls-connect._tcp\t192.168.0.5:41234
    maccare-Ab12Cd34\t_adb-tls-pairing._tcp.\t192.168.0.5:37123
    something else

    """

    @Test func readsServices() {
        let found = WirelessService.parse(Self.services)
        #expect(found.map(\.name) == ["adb-R58N123-aBcDeF", "maccare-Ab12Cd34"])
        #expect(found.map(\.isPairing) == [false, true])
        #expect(found.map(\.address) == ["192.168.0.5:41234", "192.168.0.5:37123"])
        #expect(WirelessService.name(inSerial: "adb-R58N123-aBcDeF._adb-tls-connect._tcp") == "adb-R58N123-aBcDeF")
        #expect(WirelessService.name(inSerial: "192.168.0.5:5555") == nil)
        #expect(AndroidClient.pairedName(in: "Successfully paired to 192.168.0.5:37123 [guid=adb-R58N123-aBcDeF]") == "adb-R58N123-aBcDeF")
    }

    @Test func codeIsNewEachTimeAndSafe() {
        let (a, b) = (PairingCode(), PairingCode())
        #expect(a != b)
        #expect(a.text.wholeMatch(of: /WIFI:T:ADB;S:maccare-[A-Za-z0-9]{8};P:[A-Za-z0-9]{12};;/) != nil)
    }

    @Test func connectsOnlyKnownPhonesThatAreMissing() throws {
        final class Log: @unchecked Sendable { var connects: [String] = []; var devices = "" }
        let log = Log()
        var client = AndroidClient(adb: "/adb", emulator: nil)
        client.run = { _, arguments, _ in
            if arguments.first == "connect" { log.connects.append(arguments[1]) }
            return Data((arguments.first == "mdns" ? Self.services : arguments.first == "devices" ? log.devices : "").utf8)
        }
        try client.connectPaired(["other"])
        #expect(log.connects.isEmpty)
        try client.connectPaired(["adb-R58N123-aBcDeF"])
        #expect(log.connects == ["adb-R58N123-aBcDeF._adb-tls-connect._tcp"])
        for serial in ["adb-R58N123-aBcDeF._adb-tls-connect._tcp", "192.168.0.5:41234"] {
            log.devices = "List of devices attached\n\(serial) device model:Pixel_8\n"
            try client.connectPaired(["adb-R58N123-aBcDeF"])
        }
        #expect(log.connects.count == 1)
    }
}

struct FlutterToolTests {
    private let home: TemporaryHome

    init() throws { home = try TemporaryHome() }

    private func program(_ path: String, _ text: String = "#!/bin/sh\n") throws {
        try home.write(path, text)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: home.path + "/" + path)
    }

    @Test func projectDecidesFirst() throws {
        try home.folder("app")
        try program("shell/flutter")
        let shell = ["PATH": home.path + "/shell"]
        func find() throws -> String { try FlutterTool.find(for: home.path + "/app", homeDirectory: home.path, shell: shell).executable }
        #expect(try find() == home.path + "/shell/flutter")
        try program("sdk/bin/flutter")
        try home.write("app/android/local.properties", "sdk.dir=/x\nflutter.sdk=\(home.path)/sdk\n")
        #expect(try find() == home.path + "/sdk/bin/flutter")
        try program("app/.fvm/flutter_sdk/bin/flutter")
        #expect(try find() == home.path + "/app/.fvm/flutter_sdk/bin/flutter")
        #expect(FlutterTool.variables(in: "Welcome!\nMACCARE:PATH=/a:/b c\nMACCARE:JAVA_HOME=\n") == ["PATH": "/a:/b c"])
    }

    /// A stand-in that speaks Flutter's machine mode.
    @Test func sessionReloadsAndStops() async throws {
        try program("flutter", #"""
        #!/bin/sh
        printf '%s\n' 'Launching'
        printf '%s\n' '[{"event":"app.start","params":{"appId":"a1"}}]'
        printf '%s\n' '[{"event":"app.progress","params":{"appId":"a1","id":"0","message":"Running Gradle"}}]'
        printf '%s\n' '[{"event":"app.log","params":{"appId":"a1","log":"hello\nworld"}}]'
        printf '%s\n' '[{"event":"app.log","params":{"appId":"a1","log":"bad","error":true}}]'
        printf '%s\n' '[{"event":"app.started","params":{"appId":"a1"}}]'
        while read -r line; do
          case "$line" in
            *app.restart*) printf '%s\n' '[{"id":1,"result":{"code":0,"message":"Reloaded 1 of 700 libraries"}}]';;
            *app.stop*) exit 0;;
          esac
        done
        """#)
        let tool = FlutterTool(executable: home.path + "/flutter", environment: [:])
        let session = FlutterSession(folder: home.path, target: .mac) { tool }
        var lines: [LogLine] = []
        func wait(_ condition: (FlutterSession.Update) -> Bool) async throws -> Bool {
            for _ in 0..<100 {
                let update = session.take()
                lines += update.lines
                if condition(update) { return true }
                try await Task.sleep(for: .milliseconds(50))
            }
            return false
        }
        #expect(try await wait { $0.phase == .running })
        #expect(lines.map(\.text) == ["Launching", "hello", "world", "bad"])
        #expect(lines.last?.level == .error)
        session.reload(restart: false)
        #expect(try await wait { $0.note == "Reloaded 1 of 700 libraries" && !$0.isReloading })
        session.stop()
        #expect(try await wait { $0.phase == .ended(nil) })
    }

    @Test func buildProblems() {
        #expect(FlutterBuild.problem(in: ["x", "* What went wrong:", "Execution failed for task ':app:x'.", "> No key", "* Try:", "y"]) == "Execution failed for task ':app:x'.\n> No key")
        #expect(FlutterBuild.problem(in: ["lib/main.dart:3:1: Error: Expected ';'", "more", "Gradle error"]) == "lib/main.dart:3:1: Error: Expected ';'")
        #expect(FlutterBuild.problem(in: []) == "The build failed.")
    }
}

struct AppDownloadTests {
    private let home: TemporaryHome

    init() throws { home = try TemporaryHome() }

    private func app(_ name: String, bytes: Int, fill: UInt8) async throws -> SharedApp {
        let path = try home.file("\(name).apk")
        try Data(repeating: fill, count: bytes).write(to: URL(fileURLWithPath: path))
        let apk = FlutterArtifact(kind: .apk, path: path, size: Int64(bytes), date: .now)
        return try await SharedApp.prepare(apk, name: name, version: "1.0.0+1")
    }

    @Test func ranges() {
        #expect(AppDownloadServer.range("bytes=0-", size: 10) == .part(0..<10))
        #expect(AppDownloadServer.range("bytes=2-4", size: 10) == .part(2..<5))
        #expect(AppDownloadServer.range("bytes=2-99", size: 10) == .part(2..<10))
        #expect(AppDownloadServer.range("bytes=-3", size: 10) == .part(7..<10))
        #expect(AppDownloadServer.range("bytes=10-", size: 10) == .impossible)
        #expect(AppDownloadServer.range("bytes=0-1,4-5", size: 10) == .whole)
    }

    @Test func servesOnlyWithTheSecretWord() async throws {
        let first = try await app("My <App>", bytes: 3_000_000, fill: 7)
        let (events, sink) = AsyncStream.makeStream(of: AppDownloadServer.Event.self)
        let server = try AppDownloadServer(app: first, isLocalOnly: true) { sink.yield($0) }
        defer { server.stop() }
        var iterator = events.makeAsyncIterator()
        guard case let .started(port)? = await iterator.next() else { Issue.record("not started"); return }
        let base = "http://127.0.0.1:\(port)"
        let session = URLSession(configuration: .ephemeral)
        func get(_ path: String, range: String? = nil) async throws -> (Data, HTTPURLResponse) {
            var request = URLRequest(url: URL(string: base + path)!)
            if let range { request.setValue(range, forHTTPHeaderField: "Range") }
            let (data, response) = try await session.data(for: request)
            return (data, response as! HTTPURLResponse)
        }
        for path in ["/", "/app.apk", "/wrong/app.apk", server.path + "../../etc/passwd"] { #expect(try await get(path).1.statusCode == 404, "\(path)") }
        let page = String(decoding: try await get(server.path).0, as: UTF8.self)
        #expect(page.contains("My &lt;App&gt;") && page.contains(server.path + "app.apk"))

        let (data, response) = try await get(server.path + "app.apk")
        #expect(data == Data(repeating: 7, count: 3_000_000))
        #expect(response.value(forHTTPHeaderField: "Content-Type") == "application/vnd.android.package-archive")
        #expect(response.value(forHTTPHeaderField: "Content-Disposition") == "attachment; filename=\"My--App--1.0.0-1.apk\"")
        #expect(await iterator.next() == .downloaded)
        let (part, partial) = try await get(server.path + "app.apk", range: "bytes=2999990-")
        #expect(part.count == 10 && partial.statusCode == 206)

        // A new build is offered at the same address, and the old copy is not needed any more.
        let second = try await app("Next", bytes: 10, fill: 9)
        server.replace(with: second)
        first.remove()
        #expect(try await get(server.path + "app.apk").0 == Data(repeating: 9, count: 10))
        second.remove()
    }
}
