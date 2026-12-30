// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import MacCareCore
import Observation

/// Builds a Flutter app and offers it to phones that scan a code. One app at a time.
/// Nothing is shared until the user asks for it, and it ends after a while, when it is stopped or when MacCare quits.
@MainActor
@Observable
final class AppShareStore {
    enum Reach: String, Codable, CaseIterable {
        case wifi, anywhere
    }

    struct Options: Codable, Equatable {
        var reach = Reach.wifi
        var includes32Bit = false
    }

    private static let optionsPreference = Preference(key: "flutter.share", defaultValue: Options())
    static let duration: TimeInterval = 2 * 60 * 60
    private static let keptLines = 400

    var options: Options {
        didSet {
            guard options != oldValue else { return }
            Self.optionsPreference.save(options)
            // The same app, reachable in another way.
            if options.reach != oldValue.reach, let app { serve(app) }
        }
    }

    /// Folder of the app that is built or shared.
    private(set) var folder: String?
    private(set) var isBuilding = false
    /// The last thing the build said.
    private(set) var progress = ""
    private(set) var problem: String?
    private(set) var app: SharedApp?
    private(set) var downloads = 0
    private(set) var ends: Date?
    private var port: Int?
    private var localAddress: String?

    @ObservationIgnored private let tunnels: TunnelStore
    @ObservationIgnored private var server: AppDownloadServer?
    @ObservationIgnored private var serverID: UUID?
    @ObservationIgnored private var building: Task<Void, Never>?
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private let sleepBlocker = SleepBlocker()

    init(tunnels: TunnelStore) {
        self.tunnels = tunnels
        options = Self.optionsPreference.load()
    }

    var isSharing: Bool { app != nil }
    var canReachAnywhere: Bool { tunnels.isInstalled }

    /// What the phone opens. Nil until the link is ready.
    var link: String? {
        guard let server, let port else { return nil }
        switch options.reach {
        case .wifi: return localAddress.map { "http://\($0):\(port)\(server.path)" }
        case .anywhere:
            guard case let .ready(address)? = tunnels.links[port] else { return nil }
            return address.absoluteString + server.path
        }
    }

    /// Why there is no link, once it is clear that none is coming.
    var linkProblem: String? {
        guard isSharing, let port else { return nil }
        switch options.reach {
        case .wifi: return localAddress == nil ? "This Mac is not in a network." : nil
        case .anywhere:
            if !canReachAnywhere { return "This needs Cloudflare's free tool. Install it in Terminal with: brew install cloudflared" }
            return tunnels.links[port] == nil ? tunnels.problems[port] ?? "The link was stopped." : nil
        }
    }

    // MARK: - Build

    /// Another build of the app that is already shared keeps its address.
    func build(_ folder: String, info: FlutterProjectInfo) {
        guard !isBuilding else { return }
        if folder != self.folder { stop() }
        self.folder = folder
        isBuilding = true
        problem = nil
        progress = "Starting Flutter…"
        let includes32Bit = options.includes32Bit
        building = Task {
            // Files keep whole seconds on some disks.
            let start = Date.now.addingTimeInterval(-2)
            var lines: [String] = []
            var status: Int32 = -1
            for await event in FlutterBuild.apk(in: folder, includes32Bit: includes32Bit) {
                switch event {
                case let .line(line):
                    guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
                    lines.append(line)
                    if lines.count > Self.keptLines { lines.removeFirst() }
                    progress = line
                case let .ended(code): status = code
                }
            }
            guard !Task.isCancelled else { return }
            isBuilding = false
            if status != 0 {
                problem = FlutterBuild.problem(in: lines)
            } else if let apk = FlutterBuild.newestAPK(in: folder, since: start) ?? FlutterBuild.newestAPK(in: folder) {
                await share(apk, of: folder, info: info)
            } else {
                problem = "The build finished, but there is no APK in build/app/outputs/flutter-apk."
            }
        }
    }

    func cancelBuild() {
        building?.cancel()
        building = nil
        isBuilding = false
        if !isSharing { folder = nil }
    }

    // MARK: - Share

    /// Offers a finished APK.
    func share(_ apk: FlutterArtifact, of folder: String, info: FlutterProjectInfo) async {
        if folder != self.folder { stop() }
        self.folder = folder
        problem = nil
        do {
            let name = info.name ?? (folder as NSString).lastPathComponent
            let new = try await SharedApp.prepare(apk, name: name, version: info.version?.description ?? "–")
            // Stopped, or another app was chosen in the meantime.
            guard folder == self.folder else { return new.remove() }
            let old = app
            app = new
            if let server { server.replace(with: new) } else { serve(new) }
            old?.remove()
            extend()
        } catch {
            problem = error.localizedDescription
        }
    }

    func extend() { ends = .now.addingTimeInterval(Self.duration) }

    /// A new link after the old one ended.
    func retry() { if let app { serve(app) } }

    func stop() {
        cancelBuild()
        endServer()
        watching?.cancel()
        watching = nil
        sleepBlocker.stop()
        app?.remove()
        app = nil
        folder = nil
        ends = nil
        downloads = 0
        problem = nil
    }

    private func serve(_ app: SharedApp) {
        endServer()
        do {
            let id = UUID()
            serverID = id
            server = try AppDownloadServer(app: app, isLocalOnly: options.reach == .anywhere) { [weak self] event in
                Task { @MainActor in
                    // A server that was replaced can still report.
                    if let self, self.serverID == id { self.handle(event) }
                }
            }
        } catch {
            problem = error.localizedDescription
        }
        sleepBlocker.start(keepsDisplayOn: false)
        localAddress = LocalAddress.current()
        watch()
    }

    private func endServer() {
        if let port { tunnels.stop(port: port) }
        port = nil
        serverID = nil
        server?.stop()
        server = nil
    }

    private func handle(_ event: AppDownloadServer.Event) {
        switch event {
        case let .started(port):
            self.port = port
            if options.reach == .anywhere, canReachAnywhere { tunnels.start(port: port) }
        case .downloaded: downloads += 1
        case let .failed(reason): problem = reason
        }
    }

    /// Follows the address of this Mac and ends the sharing when its time is over.
    private func watch() {
        guard watching == nil else { return }
        watching = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5), tolerance: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                let address = LocalAddress.current()
                if address != self.localAddress { self.localAddress = address }
                if let ends = self.ends, ends < .now, !self.isBuilding { return self.stop() }
            }
        }
    }
}
