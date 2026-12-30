// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import MacCareCore

struct CommandStreamTests {
    @Test func readsLinesAndTheExitCode() async {
        var events: [CommandEvent] = []
        for await event in CommandStream.run("/bin/sh", ["-c", "echo one; echo two >&2; printf three; exit 3"]) { events.append(event) }
        #expect(events.last == .ended(status: 3))
        #expect(Set(events.dropLast()) == [.line("one"), .line("two"), .line("three")])
    }

    /// Nothing may keep running when nobody reads the output any more.
    @Test func stopsTheToolWhenReadingEnds() async throws {
        let marker = FileManager.default.temporaryDirectory.appending(path: "maccare-\(UUID().uuidString)").path
        defer { try? FileManager.default.removeItem(atPath: marker) }
        let reading = Task {
            for await event in CommandStream.run("/bin/sh", ["-c", "echo started; sleep 2; touch \"$1\"", "sh", marker], endsWithApp: true) {
                if event == .line("started") { break }
            }
        }
        await reading.value
        try await Task.sleep(for: .seconds(3))
        #expect(!FileManager.default.fileExists(atPath: marker))
    }

    @Test func joinsLinesThatArriveInPieces() {
        let splitter = LineSplitter()
        #expect(splitter.add(Data("hel".utf8)).isEmpty)
        #expect(splitter.add(Data("lo\r\nwor".utf8)) == ["hello"])
        #expect(splitter.add(Data("ld\n\nlast".utf8)) == ["world", ""])
        #expect(splitter.rest() == "last")
        #expect(splitter.rest() == nil)
    }

    @Test func cutsALineThatNeverEnds() {
        let splitter = LineSplitter()
        let lines = splitter.add(Data(repeating: 65, count: 70_000))
        #expect(lines.count == 1)
        #expect(splitter.rest() == nil)
    }

    @Test func findsInstalledTools() throws {
        let home = try TemporaryHome()
        try home.file("bin/mytool")
        #expect(InstalledTool.path(of: "mytool", alsoIn: [home.path + "/bin"]) == nil)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: home.path + "/bin/mytool")
        #expect(InstalledTool.path(of: "mytool", alsoIn: [home.path + "/bin"]) == home.path + "/bin/mytool")
    }
}

extension CommandEvent: Hashable {
    public func hash(into hasher: inout Hasher) { hasher.combine(String(describing: self)) }
}

struct TunnelTests {
    @Test func readsTheAddress() {
        let line = "2026-12-26T10:00:00Z INF |  https://quiet-river-1234.trycloudflare.com                                |"
        #expect(TunnelClient.address(in: line)?.absoluteString == "https://quiet-river-1234.trycloudflare.com")
        #expect(TunnelClient.address(in: "2026-12-26T10:00:00Z INF Requesting new quick Tunnel on trycloudflare.com...") == nil)
        #expect(TunnelClient.address(in: "see https://developers.cloudflare.com/cloudflare-one/") == nil)
    }

    @Test func readsProblems() {
        #expect(TunnelClient.problem(in: "2026-12-26T10:00:00Z ERR failed to request quick Tunnel: timeout") == "failed to request quick Tunnel: timeout")
        #expect(TunnelClient.problem(in: "2026-12-26T10:00:00Z INF Registered tunnel connection") == nil)
    }

    @Test func asksTheServerAsLocalhost() {
        #expect(TunnelClient.arguments(port: 3000) == ["tunnel", "--no-autoupdate", "--url", "http://localhost:3000", "--http-host-header", "localhost:3000"])
    }

    /// The name of a new link exists a little later than `cloudflared` says. Opening it too early makes phones remember a "no".
    @Test func waitsUntilTheNameExists() async throws {
        final class Counter: @unchecked Sendable { var asked = 0 }
        let home = try TemporaryHome()
        try home.write("cloudflared", "#!/bin/sh\necho 'INF https://a-b-c.trycloudflare.com'\necho 'INF Registered tunnel connection'\nexec sleep 20\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: home.path + "/cloudflared")
        let counter = Counter()
        var client = TunnelClient(executable: home.path + "/cloudflared")
        client.nameState = { host in
            counter.asked += 1
            return host == "a-b-c.trycloudflare.com" && counter.asked > 2 ? .known : counter.asked == 2 ? .unclear : .missing
        }
        var iterator = client.open(port: 3000).makeAsyncIterator()
        #expect(await iterator.next() == .ready(URL(string: "https://a-b-c.trycloudflare.com")!))
        #expect(counter.asked == 3)
    }

    @Test func saysWhenTheToolIsMissing() async {
        var events: [TunnelEvent] = []
        for await event in TunnelClient(executable: nil).open(port: 3000) { events.append(event) }
        #expect(events == [.ended("cloudflared is not installed.")])
    }
}

struct LocalServiceTests {
    @Test func readsHomebrewServices() throws {
        let json = #"[{"name":"redis","status":"started","user":"me"},{"name":"postgresql@18","status":"none"},{"name":"php","status":"error","exit_code":1}]"#
        let services = try BrewClient.parse(Data(json.utf8))
        #expect(services.map(\.name) == ["php", "postgresql@18", "redis"])
        #expect(services.map(\.state) == [.failed, .stopped, .running])
    }

    @Test func refusesNamesThatAreOptions() {
        let client = BrewClient(executable: "/usr/bin/true")
        #expect(throws: (any Error).self) { try client.perform(.stop, on: "--all") }
        #expect(throws: (any Error).self) { try client.perform(.stop, on: "redis; rm -rf") }
    }

    @Test func passesTheActionToHomebrew() throws {
        nonisolated(unsafe) var seen: [String] = []
        var client = BrewClient(executable: "/opt/homebrew/bin/brew")
        client.run = { _, arguments, _ in
            seen = arguments
            return ""
        }
        try client.perform(.restart, on: "postgresql@18")
        #expect(seen == ["services", "restart", "postgresql@18"])
    }

    @Test func readsContainers() {
        let output = """
        {"ID":"abc123","Names":"shop-db-1","Image":"postgres:16","State":"running","Status":"Up 2 hours","Ports":"0.0.0.0:5432->5432/tcp, :::5432->5432/tcp","Labels":"a=b,com.docker.compose.project=shop"}
        {"ID":"def456","Names":"cache","Image":"redis","State":"exited","Status":"Exited (0) 3 days ago","Ports":"","Labels":""}
        not json
        """
        let containers = DockerClient.parseContainers(output)
        #expect(containers.map(\.name) == ["cache", "shop-db-1"])
        #expect(containers.last?.ports == [5432])
        #expect(containers.last?.project == "shop")
        #expect(containers.last?.isRunning == true)
        #expect(containers.first?.isRunning == false)
    }
}

struct IdentityTests {
    @Test func readsRemoteNames() {
        #expect(IdentityReader.remoteName("git@github.com:owner/repo.git") == "github.com/owner/repo")
        #expect(IdentityReader.remoteName("https://github.com/owner/repo.git") == "github.com/owner/repo")
        // A token in the address must never be shown.
        #expect(IdentityReader.remoteName("https://user:ghp_secret@github.com/owner/repo") == "github.com/owner/repo")
        #expect(IdentityReader.remoteName("ssh://git@gitlab.com/group/repo.git") == "gitlab.com/group/repo")
        #expect(IdentityReader.remoteName("") == nil)
    }

    @Test func readsTheGitHubAccountWithoutItsToken() {
        let hosts = """
        github.com:
            oauth_token: gho_secret
            user: octocat
            git_protocol: https
        example.com:
            user: other
        """
        #expect(IdentityReader.gitHubUser(inHosts: hosts) == "octocat")
        #expect(IdentityReader.gitHubUser(inHosts: "example.com:\n    user: other\n") == nil)
    }

    @Test func readsTheGoogleCloudAccount() {
        #expect(IdentityReader.googleCloudAccount(inConfiguration: "[core]\naccount = me@example.com\nproject = shop\n") == "me@example.com")
        #expect(IdentityReader.googleCloudAccount(inConfiguration: "[core]\nproject = shop\n") == nil)
    }

    @Test func readsTheFirebaseProject() throws {
        let home = try TemporaryHome()
        try home.write("app/.firebaserc", #"{"projects":{"default":"shop-dev","live":"shop-prod"}}"#)
        #expect(IdentityReader.firebaseProject(inFolder: home.path + "/app", active: nil) == "shop-dev")
        #expect(IdentityReader.firebaseProject(inFolder: home.path + "/app", active: "live") == "shop-prod")
        #expect(IdentityReader.firebaseProject(inFolder: home.path + "/app", active: "another-id") == "another-id")
        #expect(IdentityReader.firebaseProject(inFolder: home.path + "/none", active: nil) == nil)
    }

    /// Uses a real repository in a temporary folder. The user's own Git settings are not changed.
    @Test func changesTheEmailOfOneRepositoryOnly() async throws {
        let home = try TemporaryHome()
        guard let git = GitClient().executable else { return }
        let repository = try home.folder("work/app")
        _ = try CommandRunner.run(git, ["-C", repository, "init", "--quiet"])
        let reader = IdentityReader(homeDirectory: home.path, git: git)
        try await reader.setEmail("me@work.example", inRepository: repository)
        let project = Project(path: repository, isRepository: true, packages: [])
        #expect(await reader.identity(of: project).email == "me@work.example")
        #expect(try String(contentsOfFile: repository + "/.git/config", encoding: .utf8).contains("me@work.example"))
        await #expect(throws: (any Error).self) { try await reader.setEmail("not an email", inRepository: repository) }
    }
}

struct FlutterReleaseTests {
    private let pubspec = """
    name: shop_app
    description: "A shop."
    version: 1.4.2+17 # keep in step with the store

    environment:
      sdk: ^3.5.0
    """

    @Test func readsTheVersion() {
        #expect(Pubspec.version(in: pubspec)?.description == "1.4.2+17")
        #expect(Pubspec.name(in: pubspec) == "shop_app")
        #expect(Pubspec.version(in: "name: x\n") == nil)
        #expect(PubspecVersion("1.0.0")?.build == nil)
        #expect(PubspecVersion("1.0") == nil)
    }

    @Test func raisesTheVersion() {
        let version = PubspecVersion("1.4.2+17")!
        #expect(version.raised(.build).description == "1.4.2+18")
        #expect(version.raised(.patch).description == "1.4.3+18")
        #expect(version.raised(.minor).description == "1.5.0+18")
        #expect(version.raised(.major).description == "2.0.0+18")
        #expect(PubspecVersion("1.0.0")!.raised(.patch).description == "1.0.1+1")
    }

    @Test func changesOnlyTheVersionLine() throws {
        let home = try TemporaryHome()
        try home.write("app/pubspec.yaml", pubspec)
        #expect(try Pubspec.raise(.minor, inFolder: home.path + "/app").description == "1.5.0+18")
        let text = try String(contentsOfFile: home.path + "/app/pubspec.yaml", encoding: .utf8)
        #expect(text == pubspec.replacingOccurrences(of: "1.4.2+17", with: "1.5.0+18"))
    }

    @Test func refusesAFileWithoutAVersion() throws {
        let home = try TemporaryHome()
        try home.write("app/pubspec.yaml", "name: x\nversion: next\n")
        #expect(throws: (any Error).self) { try Pubspec.raise(.patch, inFolder: home.path + "/app") }
        #expect(try String(contentsOfFile: home.path + "/app/pubspec.yaml", encoding: .utf8) == "name: x\nversion: next\n")
    }

    @Test func readsAppIDs() {
        #expect(FlutterReleaseReader.androidID(inGradle: "defaultConfig {\n  applicationId = \"com.example.shop\"\n}") == "com.example.shop")
        #expect(FlutterReleaseReader.androidID(inGradle: "applicationId 'com.example.shop'") == "com.example.shop")
        let project = "PRODUCT_BUNDLE_IDENTIFIER = com.example.shop.RunnerTests;\nPRODUCT_BUNDLE_IDENTIFIER = \"com.example.shop\";"
        #expect(FlutterReleaseReader.iosID(inProject: project) == "com.example.shop")
    }

    @Test func findsReleaseFiles() throws {
        let home = try TemporaryHome()
        try home.file("app/build/app/outputs/flutter-apk/app-release.apk", bytes: 2000)
        try home.file("app/build/app/outputs/flutter-apk/app-debug.apk")
        try home.file("app/build/app/outputs/bundle/release/app-release.aab")
        try home.file("app/build/app/outputs/bundle/debug/app-debug.aab")
        try home.file("app/build/ios/ipa/Shop.ipa")
        let artifacts = FlutterReleaseReader.artifacts(in: home.path + "/app")
        #expect(Set(artifacts.map { $0.path.lastPathComponent }) == ["app-release.apk", "app-release.aab", "Shop.ipa"])
        #expect(artifacts.first { $0.kind == .apk }?.size == 2000)
    }

    @Test func findsWhereAnAppCanRun() throws {
        let home = try TemporaryHome()
        try home.folder("app/macos")
        #expect(FlutterReleaseReader.read(home.path + "/app").localTargets == [.mac])
        #expect(FlutterTarget.mac.command == "flutter run -d 'macos'")

        func device(_ state: Device.State, serial: String?) -> Device {
            Device(id: "Pixel_9", name: "Pixel 9", detail: "", kind: .emulator, state: state, serial: serial)
        }
        // Flutter knows a running emulator by its serial number, not by its name.
        #expect(FlutterTarget(device: device(.ready, serial: "emulator-5554"))?.id == "emulator-5554")
        #expect(FlutterTarget(device: device(.off, serial: nil)) == nil)
    }

    @Test func readsKeyFingerprints() {
        let output = """
        Alias name: androiddebugkey
        Certificate fingerprints:
        \t SHA1: AA:BB:CC
        \t SHA256: 11:22:33
        Signature algorithm name: SHA256withRSA
        """
        let found = FlutterReleaseReader.fingerprints(in: output)
        #expect(found?.sha1 == "AA:BB:CC")
        #expect(found?.sha256 == "11:22:33")
        #expect(FlutterReleaseReader.fingerprints(in: "keytool error: java.io.IOException") == nil)
    }

    @Test func readsKeyProperties() throws {
        let properties = FlutterReleaseReader.properties(in: "# release key\nstorePassword=a=b\nkeyAlias = upload\nstoreFile=../upload.jks\n")
        #expect(properties == ["storePassword": "a=b", "keyAlias": "upload", "storeFile": "../upload.jks"])
        let home = try TemporaryHome()
        try home.file("app/android/upload.jks")
        try home.folder("app/android/app")
        // macOS writes the temporary folder without its `/private` in front.
        #expect(FlutterReleaseReader.keystore("../upload.jks", inProject: home.path + "/app") == ((home.path + "/app/android/upload.jks") as NSString).standardizingPath)
        #expect(FlutterReleaseReader.keystore("missing.jks", inProject: home.path + "/app") == nil)
    }
}

struct DeviceToolTests {
    @Test func readsLogLevels() {
        #expect(LogParser.androidLevel("12-26 14:03:11.123  1234  5678 E flutter : Unhandled Exception") == .error)
        #expect(LogParser.androidLevel("12-26 14:03:11.123  1234  5678 W System  : slow") == .warning)
        #expect(LogParser.androidLevel("12-26 14:03:11.123  1234  5678 D Tag: x") == .debug)
        #expect(LogParser.androidLevel("--------- beginning of main") == .info)
        #expect(LogParser.appleLevel("2026-12-26 14:03:11.123 E  Runner[12:34] failed") == .error)
        #expect(LogParser.appleLevel("2026-12-26 14:03:11.123 Db Runner[12:34] detail") == .debug)
        #expect(LogParser.appleLevel("Filtering the log data") == .info)
    }

    @Test func collectsLogLinesAndStops() async throws {
        let log = DeviceLog(level: LogParser.androidLevel) { ("/bin/sh", ["-c", "echo '12-26 14:03:11.123  1  1 E a: b'; echo plain"]) }
        var lines: [LogLine] = []
        var ended: String?
        for _ in 0..<40 where ended == nil {
            try await Task.sleep(for: .milliseconds(50))
            let taken = log.take()
            lines += taken.lines
            ended = taken.ended
        }
        #expect(lines.map(\.level) == [.error, .info])
        #expect(lines.map(\.id) == [0, 1])
        #expect(ended != nil)
        #expect(log.take().lines.isEmpty)
    }

    @Test func readsFilesOfAPhone() {
        let output = """
        total 24
        drwxrwx--x  5 root sdcard_rw   3452 2026-11-02 10:15 Android
        drwxrwx---  2 root sdcard_rw   3452 2026-12-01 09:00 DCIM
        -rw-rw----  1 root sdcard_rw 104857 2026-12-20 18:30 My Report (1).pdf
        lrwxrwxrwx  1 root root          21 2026-01-01 00:00 link -> /storage/self/primary
        -rw-rw----  1 root sdcard_rw      0 2026-12-20 18:30 .nomedia
        """
        let files = DeviceStorage.parse(output)
        #expect(files.map(\.name) == ["Android", "DCIM", "link", ".nomedia", "My Report (1).pdf"])
        #expect(files.map(\.isFolder) == [true, true, true, false, false])
        #expect(files.last?.size == 104_857)
    }

    @Test func staysInsideTheSharedStorage() {
        #expect(DeviceStorage.isInside("/sdcard/Download"))
        #expect(!DeviceStorage.isInside("/sdcard/../data"))
        #expect(!DeviceStorage.isInside("/data/local"))
        #expect(!DeviceStorage.isInside("/sdcard/a\nb"))
        #expect(DeviceStorage.parent(of: "/sdcard/Download/x") == "/sdcard/Download")
        #expect(DeviceStorage.parent(of: "/sdcard") == nil)
    }

    @Test func readsWirelessAddresses() throws {
        #expect(try AndroidClient.endpoint(" 192.168.0.5 ", defaultPort: 5555) == "192.168.0.5:5555")
        #expect(try AndroidClient.endpoint("192.168.0.5:41234", defaultPort: 5555) == "192.168.0.5:41234")
        #expect(throws: (any Error).self) { try AndroidClient.endpoint("-s evil", defaultPort: 5555) }
        #expect(throws: (any Error).self) { try AndroidClient.endpoint("", defaultPort: 5555) }
        #expect(AndroidClient.wifiAddress(in: "    inet 192.168.0.23/24 brd 192.168.0.255 scope global wlan0") == "192.168.0.23")
        #expect(AndroidClient.wifiAddress(in: "Device \"wlan0\" does not exist.") == nil)
    }
}
