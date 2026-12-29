// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Darwin
import Foundation
import ImageIO
import Testing
@testable import MacCareCore

struct PortScannerTests {
    /// Opens a real port and finds it.
    @Test(arguments: [true, false]) func findsOwnPort(isLocalOnly: Bool) throws {
        let handle = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(handle) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = isLocalOnly ? inet_addr("127.0.0.1") : INADDR_ANY
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                #expect(bind(handle, $0, length) == 0)
                #expect(listen(handle, 1) == 0)
                #expect(getsockname(handle, $0, &length) == 0)
            }
        }
        let port = Int(UInt16(bigEndian: address.sin_port))
        let found = PortScanner.read().filter { $0.port == port }
        #expect(found.count == 1)
        #expect(found.first?.isLocalOnly == isLocalOnly)
        #expect(found.first?.pid == getpid())
        // The app never offers to stop itself.
        #expect(found.first?.protection.isProtected == true)
    }

    /// The menu bar lists servers of a project, not ports apps and build tools take at random.
    @Test func localServers() {
        func isServer(_ port: Int, tool: DeveloperTool? = .node, project: String? = "/work/shop", protection: ProcessProtection = .allowed) -> Bool {
            ListeningPort(port: port, pid: 1, programName: "node", tool: tool, projectPath: project, isLocalOnly: true, protection: protection).isLocalServer
        }
        #expect(isServer(3000) && isServer(49151))
        #expect(!isServer(49152))
        #expect(!isServer(17929, tool: .gradle))
        #expect(!isServer(3000, project: nil))
        #expect(!isServer(3000, protection: .protected(reason: "")))
    }
}

struct DeviceParsingTests {
    @Test func simulators() throws {
        let json = #"""
        {"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-27-0":[
          {"udid":"A","name":"iPhone 17","state":"Shutdown","isAvailable":true},{"udid":"B","name":"iPhone Air","state":"Booted"},{"udid":"C","name":"iPad","state":"Booting"}],
          "com.apple.CoreSimulator.SimRuntime.watchOS-11-2":[]}}
        """#
        let devices = try SimulatorClient.parseDevices(Data(json.utf8))
        #expect(devices.map(\.id) == ["C", "B", "A"])
        #expect(devices.map(\.state) == [.starting, .ready, .off])
        #expect(devices[0].detail == "iOS 27.0")
    }

    @Test func androidPhones() {
        let text = """
        * daemon not running; starting now at tcp:5037
        List of devices attached
        emulator-5554          device product:sdk_gphone64 model:sdk_gphone64_arm64 device:emu64a transport_id:1
        R58N123                unauthorized usb:1-1 transport_id:2
        192.168.0.5:5555       device product:x model:Pixel_8 device:shiba transport_id:3

        """
        let devices = AndroidClient.parseDevices(text)
        #expect(devices.map(\.serial) == ["emulator-5554", "R58N123", "192.168.0.5:5555"])
        #expect(devices.map(\.isReady) == [true, false, true])
        #expect(devices[2].model == "Pixel 8")
        #expect(AndroidClient.parseEmulatorNames("INFO    | Storing crashdata in: /tmp\nMedium_Phone_API_36.1\n") == ["Medium_Phone_API_36.1"])
    }

    /// The commands use text from the user, so it must arrive as one word.
    @Test func linkCannotAddCommands() async throws {
        final class Log: @unchecked Sendable { var arguments: [[String]] = [] }
        let log = Log()
        var client = AndroidClient(adb: "/adb", emulator: nil)
        client.run = { _, arguments, _ in log.arguments.append(arguments); return Data("Starting: Intent".utf8) }
        try client.open("app://a'; rm -rf /sdcard; '", on: "S1")
        #expect(log.arguments == [["-s", "S1", "shell", #"am start -a android.intent.action.VIEW -d 'app://a'\''; rm -rf /sdcard; '\'''"#]])
        let output = try CommandRunner.run("/bin/sh", ["-c", "printf %s " + AndroidClient.quoted("a'; echo $HOME `id` \"x\" '")])
        #expect(output == "a'; echo $HOME `id` \"x\" '")
    }

    @Test func problemsInAndroidOutputAreFound() {
        #expect(throws: TextToolError.self) { try AndroidClient.check("Starting: Intent { }\nError: Activity not started, unable to resolve Intent") }
        #expect(throws: TextToolError.self) { try AndroidClient.check("Failure [INSTALL_FAILED_OLDER_SDK]") }
        #expect(throws: Never.self) { try AndroidClient.check("Success") }
    }

    @Test func onlyAppDataFoldersCanBeEmptied() {
        let device = "/Users/a/Library/Developer/CoreSimulator/Devices/D"
        let good = device + "/data/Containers/Data/Application/" + UUID().uuidString
        #expect(SimulatorClient.isDataContainer(good, folder: device))
        for bad in ["", "/", device, device + "/data/Containers/Data/Application", good + "/..", good + "/Documents", "/Users/a/" + UUID().uuidString] {
            #expect(!SimulatorClient.isDataContainer(bad, folder: device), "\(bad)")
        }
    }
}

struct ProjectTests {
    private let home: TemporaryHome

    init() throws { home = try TemporaryHome() }

    @Test func findsProjectsAndPackages() throws {
        try home.folder("Code/shop/.git")
        try home.write("Code/shop/web/package.json", #"{"scripts":{"build":"next build","dev":"next dev","a b; rm":"x","zeta":"z"}}"#)
        try home.write("Code/shop/web/next.config.mjs", "")
        try home.write("Code/shop/web/pnpm-lock.yaml", "")
        try home.write("Code/shop/app/pubspec.yaml", "")
        try home.write("Code/client/deep/flutter_app/pubspec.yaml", "")
        try home.write("Code/client/deep/flutter_app/android/gradlew", "")
        try home.write("Code/client/deep/flutter_app/node_modules/x/package.json", "{}")
        try home.write("Code/notes/readme.md", "")
        try home.link("Code/loop", to: home.path + "/Code")

        let projects = ProjectFinder(roots: [home.path + "/Code"]).search()
        #expect(projects.map(\.name) == ["flutter_app", "shop"])
        #expect(projects[0].kinds == [.flutter])
        #expect(!projects[0].isRepository)
        #expect(projects[1].kinds == [.flutter, .nextJS])
        let web = try #require(projects[1].packages.first { $0.kind == .nextJS })
        #expect(web.commands.map(\.line) == ["pnpm run dev", "pnpm run build", "pnpm run zeta", "pnpm install"])
    }

    @Test func realRepository() async throws {
        let git = GitClient()
        let executable = try #require(git.executable)
        let folder = try home.folder("repo")
        func run(_ arguments: String...) throws { _ = try CommandRunner.run(executable, ["-C", folder, "-c", "user.name=a", "-c", "user.email=a@a", "-c", "commit.gpgsign=false"] + arguments) }
        try run("init", "-b", "main")
        #expect(await git.status(of: folder)?.branch == "main")
        try home.write("repo/a.txt", "1")
        try run("add", ".")
        try run("commit", "-m", "one")
        try run("clone", "--bare", folder, folder + "/../remote.git")
        try run("remote", "add", "origin", folder + "/../remote.git")
        try run("fetch", "origin")
        try run("branch", "--set-upstream-to=origin/main")
        #expect(await git.status(of: folder)?.changedFiles == 0)
        try home.write("repo/a.txt", "2")
        try run("commit", "-am", "two")
        try home.write("repo/a.txt", "3")
        try home.write("repo/b.txt", "3")
        // A program named in the repository must not run just by looking at it.
        try run("config", "core.fsmonitor", "touch \(home.path)/pwned; false")
        let status = try #require(await git.status(of: folder))
        #expect(status.ahead == 1 && status.behind == 0 && status.changedFiles == 2 && status.hasUpstream)
        #expect(!home.exists("pwned"))
        #expect(await git.status(of: home.path + "/none") == nil)
    }

    @Test func terminalScriptRunsInTheFolderAndRemovesItself() throws {
        let folder = try home.folder("it's a $folder")
        let script = try TerminalScript.write(command: "pwd > out.txt; echo \"it's\" >> out.txt", folder: folder, to: URL(fileURLWithPath: home.path))
        _ = try? CommandRunner.run(script.path, [], environment: ["SHELL": "/bin/sh"], timeout: 10)
        #expect(try String(contentsOfFile: folder + "/out.txt", encoding: .utf8) == "\(folder)\nit's\n")
        #expect(!FileManager.default.fileExists(atPath: script.path))
    }
}

struct EnvFileTests {
    @Test func readsNamesOnly() {
        let file = EnvFile(parsing: """
        # comment
        A=1
        export B = "two"
        C=
        D=""
        E='' # nothing
        F=#nothing
        KEY="-----BEGIN
        INSIDE=not a variable
        END-----"
        G=a=b
        A=
        not a line
        H="esc\\"aped"
        """)
        #expect(file.variables.map(\.name) == ["A", "B", "C", "D", "E", "F", "KEY", "G", "H"])
        #expect(file.variables.filter(\.isEmpty).map(\.name) == ["A", "C", "D", "E", "F"])
    }

    @Test func comparison() throws {
        let result = EnvComparison(template: EnvFile(parsing: "A=\nB=\nC=\nD=x\r\nE="), file: EnvFile(parsing: "D=1\nB=2\nX=3\nC="))
        #expect(result.rows.map(\.name) == ["A", "E", "C", "X", "B", "D"])
        #expect(result.missingLines == "A=\nE=")
        #expect([.missing, .empty, .extra, .present].map(result.count) == [2, 1, 1, 2])
    }

    @Test func filesInFolder() throws {
        let home = try TemporaryHome()
        for name in [".env", ".env.local", "prod.env", ".envrc", "env.txt"] { try home.file("p/" + name) }
        try home.folder("p/.env.d")
        #expect(EnvFile.files(in: home.path + "/p").map(\.lastPathComponent) == [".env", ".env.local", "prod.env"])
    }
}

struct WebhookTests {
    private func parse(_ text: String, step: Int) -> HTTPRequestParser.Progress {
        var parser = HTTPRequestParser()
        let data = Data(text.utf8)
        var result = HTTPRequestParser.Progress.incomplete
        for start in stride(from: 0, to: data.count, by: step) {
            result = parser.add(data[start..<min(start + step, data.count)])
            if result != .incomplete { return result }
        }
        return result
    }

    @Test(arguments: [1, 7, 10_000]) func readsPieces(step: Int) throws {
        guard case let .complete(request) = parse("POST /a?b=1 HTTP/1.1\r\nHost: x\r\nX-Sign: a:b\r\nContent-Length: 7\r\n\r\n{\"a\":1}", step: step) else { Issue.record(); return }
        #expect(request.method == "POST" && request.path == "/a?b=1" && request.header("x-sign") == "a:b")
        #expect(request.bodyText == "{\n  \"a\": 1\n}")
        guard case let .complete(chunked) = parse("PUT / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n4;x=1\r\nabcd\r\n2\r\nef\r\n0\r\n\r\n", step: step) else { Issue.record(); return }
        #expect(chunked.bodyText == "abcdef")
    }

    @Test func refusesBadRequests() {
        #expect(parse("hello\r\n\r\n", step: 100) == .refused(400))
        #expect(parse("POST / HTTP/1.1\r\nContent-Length: -1\r\n\r\n", step: 100) == .refused(400))
        #expect(parse("POST / HTTP/1.1\r\nContent-Length: 99999999\r\n\r\n", step: 100) == .refused(413))
        #expect(parse("GET / HTTP/1.1\r\nA: " + String(repeating: "x", count: 70_000), step: 5000) == .refused(431))
        #expect(parse("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\nzz\r\n", step: 100) == .refused(400))
    }

    /// Real server, real curl, then the copied command sends the same again.
    @Test func realServer() async throws {
        let port: UInt16 = 18_787
        var received: [WebhookRequest] = []
        let body = "{\"note\":\"it's $5\"}"
        for await event in WebhookServer.run(port: port, status: 201) {
            switch event {
            case .started:
                _ = Task.detached {
                    _ = try CommandRunner.run("/usr/bin/curl", ["-s", "-m", "5", "-H", "X-Test: 1", "--data-raw", body, "http://127.0.0.1:\(port)/hook"])
                }
            case let .received(request):
                received.append(request)
                if received.count == 1 {
                    let command = request.curl(baseURL: "http://127.0.0.1:\(port)")
                    _ = Task.detached { _ = try CommandRunner.run("/bin/sh", ["-c", command + " -s -m 5"]) }
                }
            case let .failed(message): Issue.record("\(message)")
            }
            if received.count == 2 { break }
        }
        #expect(received.map(\.path) == ["/hook", "/hook"])
        #expect(received.map(\.method) == ["POST", "POST"])
        #expect(received[1].body == Data(body.utf8) && received[1].header("X-Test") == "1")

        // The port is free again after stopping, and a taken port is reported.
        try await Task.sleep(for: .milliseconds(300))
        #expect(!PortScanner.read().contains { $0.port == Int(port) })
    }

    @Test func takenPortIsReported() async throws {
        let port: UInt16 = 18_788
        let first = Task { for await event in WebhookServer.run(port: port, status: 200) { if case .failed = event { return false } }; return true }
        try await Task.sleep(for: .milliseconds(400))
        var message: String?
        for await event in WebhookServer.run(port: port, status: 200) { if case let .failed(text) = event { message = text } else { break } }
        first.cancel()
        #expect(message?.contains("used by another program") == true)
        #expect(await first.value)
    }
}

struct SiteCheckerTests {
    @Test func addresses() {
        #expect(SiteChecker.address(from: " example.com/a ")?.absoluteString == "https://example.com/a")
        #expect(SiteChecker.address(from: "http://localhost:3000")?.port == 3000)
        for bad in ["", "hello", "ftp://a.com", "https://"] { #expect(SiteChecker.address(from: bad) == nil, "\(bad)") }
    }

    @Test func statusCodes() {
        for code in [200, 204, 304, 401, 403, 405, 429] { #expect(SiteChecker.health(ofStatus: code) == .up) }
        for code in [404, 410, 500, 503, 0] { #expect(SiteChecker.health(ofStatus: code) != .up) }
    }

    @Test func localServerAndNothing() async throws {
        let server = Task { for await _ in WebhookServer.run(port: 18_789, status: 503) {} }
        try await Task.sleep(for: .milliseconds(400))
        let answer = await SiteChecker().check(URL(string: "http://127.0.0.1:18789")!)
        #expect(answer.health == .down("It answers with error 503.") && answer.milliseconds != nil && answer.certificateEnd == nil)
        server.cancel()
        try await Task.sleep(for: .milliseconds(300))
        #expect(await !SiteChecker().check(URL(string: "http://127.0.0.1:18789")!).isUp)
    }
}

struct SleepBlockerTests {
    @Test func macOSKnowsTheRequest() throws {
        func isListed() throws -> Bool { try CommandRunner.run("/usr/bin/pmset", ["-g", "assertions"]).contains("pid \(getpid())(") }
        let blocker = SleepBlocker()
        #expect(blocker.start(keepsDisplayOn: false))
        #expect(try isListed())
        #expect(blocker.start(keepsDisplayOn: true))
        blocker.stop()
        #expect(try !isListed())
    }
}

struct ImageToolTests {
    private let home: TemporaryHome

    init() throws { home = try TemporaryHome() }

    /// Colored picture with a see-through half.
    private func picture(_ width: Int, _ height: Int, isOpaque: Bool = false) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for column in 0..<(isOpaque ? width : width / 2) {
            context.setFillColor(CGColor(srgbRed: Double(column) / Double(width), green: 0.4, blue: 0.8, alpha: 1))
            context.fill(CGRect(x: column, y: 0, width: 1, height: height))
        }
        return context.makeImage()!
    }

    private func save(_ image: CGImage, _ name: String, type: String = "public.png", properties: [CFString: Any] = [:]) -> URL {
        let url = URL(fileURLWithPath: home.path + "/" + name)
        let destination = CGImageDestinationCreateWithURL(url as CFURL, type as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return url
    }

    private func properties(_ url: URL) -> [CFString: Any] {
        CGImageSourceCopyPropertiesAtIndex(CGImageSourceCreateWithURL(url as CFURL, nil)!, 0, nil) as! [CFString: Any]
    }

    @Test func turnsPhotoUprightAndRemovesPlace() async throws {
        let source = save(picture(400, 200, isOpaque: true), "photo.jpg", type: "public.jpeg", properties: [
            kCGImagePropertyOrientation: 6, kCGImageDestinationLossyCompressionQuality: 1,
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 23.8, kCGImagePropertyGPSLatitudeRef: "N"],
        ])
        #expect(properties(source)[kCGImagePropertyGPSDictionary] != nil)
        let before = try Data(contentsOf: source)
        var options = ImageOptions()
        options.quality = 0.5
        options.maximumSide = 100
        let output = try #require(try await ImageConverter().convert(source, options: options).output)
        #expect(output.lastPathComponent == "photo-small.jpg")
        let info = properties(output)
        #expect(info[kCGImagePropertyPixelWidth] as? Int == 50 && info[kCGImagePropertyPixelHeight] as? Int == 100)
        #expect(info[kCGImagePropertyGPSDictionary] == nil)
        #expect(try Data(contentsOf: source) == before)
        // A second run keeps the first copy.
        #expect(try await ImageConverter().convert(source, options: options).output?.lastPathComponent == "photo-small 2.jpg")
    }

    @Test func largerCopyIsNotWritten() async throws {
        let source = save(picture(60, 60, isOpaque: true), "a.jpg", type: "public.jpeg", properties: [kCGImageDestinationLossyCompressionQuality: 0.1])
        var options = ImageOptions()
        options.quality = 1
        #expect(try await ImageConverter().convert(source, options: options).output == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: home.path) == ["a.jpg"])
    }

    @Test func otherFormats() async throws {
        let source = save(picture(64, 64), "logo.png")
        for format in [ImageFormat.jpeg, .heic, .avif] {
            var options = ImageOptions()
            options.format = format
            let output = try #require(try await ImageConverter().convert(source, options: options).output)
            #expect(output.lastPathComponent == "logo." + format.fileExtension)
            #expect(properties(output)[kCGImagePropertyPixelWidth] as? Int == 64)
        }
        try home.file("text.png")
        await #expect(throws: TextToolError.self) { try await ImageConverter().convert(URL(fileURLWithPath: home.path + "/text.png"), options: ImageOptions()) }
    }

    /// Needs the helper from `scripts/build-webp.sh`.
    @Test func webP() async throws {
        let program = URL(fileURLWithPath: ProcessInfo.processInfo.environment["WEBP_DIR"] ?? ".build/webp").appending(path: "WebPWriter")
        guard FileManager.default.isExecutableFile(atPath: program.path) else { return }
        let source = save(picture(200, 100), "logo.png")
        var options = ImageOptions()
        options.format = .webP
        let output = try #require(try await ImageConverter(webP: WebPEncoder(program: program)).convert(source, options: options).output)
        let info = properties(output)
        #expect(info[kCGImagePropertyPixelWidth] as? Int == 200 && info[kCGImagePropertyHasAlpha] as? Bool == true)
        #expect(CGImageSourceGetType(CGImageSourceCreateWithURL(output as CFURL, nil)!) as String? == "org.webmproject.webp")
    }

    @Test func iconSet() async throws {
        let source = save(picture(1024, 1024), "brand.png")
        let folder = try await IconSet.create(from: source, in: URL(fileURLWithPath: home.path))
        #expect(folder.lastPathComponent == "brand icons")
        let iOS = folder.appending(path: "Flutter/ios/Runner/Assets.xcassets/AppIcon.appiconset")
        let contents = try JSONSerialization.jsonObject(with: Data(contentsOf: iOS.appending(path: "Contents.json"))) as? [String: Any]
        let images = try #require(contents?["images"] as? [[String: String]])
        #expect(images.count == 19)
        for image in images {
            let info = properties(iOS.appending(path: image["filename"]!))
            let points = try #require(Double(image["size"]!.split(separator: "x")[0]))
            #expect(info[kCGImagePropertyPixelWidth] as? Int == Int(points * Double(image["scale"]!.dropLast())!))
            #expect(info[kCGImagePropertyHasAlpha] as? Bool != true)
        }
        #expect(properties(folder.appending(path: "Flutter/android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png"))[kCGImagePropertyPixelWidth] as? Int == 192)
        let icon = CGImageSourceCreateWithURL(folder.appending(path: "Next.js/app/favicon.ico") as CFURL, nil)!
        #expect(CGImageSourceGetCount(icon) == 3)
        await #expect(throws: TextToolError.self) { try await IconSet.create(from: save(picture(600, 500), "wide.png"), in: URL(fileURLWithPath: home.path)) }
    }
}
