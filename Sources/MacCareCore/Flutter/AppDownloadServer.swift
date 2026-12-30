// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Network

/// The app a phone gets from `AppDownloadServer`.
public struct SharedApp: Sendable, Equatable {
    public let name: String
    public let version: String
    public let size: Int64
    public let date: Date
    /// A copy, so a new build does not break a download that is under way.
    let file: URL

    /// Copies the APK into a folder of its own. On a Mac disk the copy takes no time and no space.
    public static func prepare(_ apk: FlutterArtifact, name: String, version: String) async throws -> SharedApp {
        try await inBackground {
            let folder = FileManager.default.temporaryDirectory.appending(path: "MacCareShare-\(UUID().uuidString)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appending(path: "app.apk")
            try FileManager.default.copyItem(at: URL(fileURLWithPath: apk.path), to: file)
            let size = (try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.int64Value ?? 0
            return SharedApp(name: name, version: version, size: size, date: apk.date, file: file)
        }
    }

    /// Downloads that already opened the file still finish.
    public func remove() { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }

    var fileName: String {
        let clean = "\(name)-\(version)".map { $0.isASCII && ($0.isLetter || $0.isNumber || "._-".contains($0)) ? $0 : "-" }
        return String(clean) + ".apk"
    }
}

/// Small web server with one page and one file, for a phone that scanned a QR code.
/// The address holds a long random word. Without it, nothing is answered but "not found".
public final class AppDownloadServer: @unchecked Sendable {
    public enum Event: Sendable, Equatable {
        case started(port: Int)
        case downloaded
        case failed(String)
    }

    private static let maximumConnections = 40
    /// A phone that takes nothing for this long is gone.
    private static let idleSeconds = 60.0
    private static let chunk = 256 * 1024

    private let queue = DispatchQueue(label: "local.maccare.download")
    private let listener: NWListener
    private let token: String
    private let report: @Sendable (Event) -> Void
    private let lock = NSLock()
    private var app: SharedApp
    private var connections: [ObjectIdentifier: NWConnection] = [:]

    /// `isLocalOnly` lets only programs on this Mac connect, such as a tunnel.
    public init(app: SharedApp, isLocalOnly: Bool, report: @escaping @Sendable (Event) -> Void) throws {
        self.app = app
        self.report = report
        token = (0..<2).map { _ in String(UInt64.random(in: .min ... .max), radix: 36) }.joined()
        let parameters = NWParameters.tcp
        if isLocalOnly { parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any) }
        listener = try NWListener(using: parameters)
        listener.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready: if let port = self?.listener.port { report(.started(port: Int(port.rawValue))) }
            case let .failed(error), let .waiting(error):
                report(.failed(error.localizedDescription))
                self?.listener.cancel()
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] in self?.accept($0) }
        listener.start(queue: queue)
    }

    deinit { listener.cancel() }

    /// Path of the page, with the secret word.
    public var path: String { "/\(token)/" }

    /// The same address offers another build from now on.
    public func replace(with app: SharedApp) { lock.withLock { self.app = app } }

    /// Also ends downloads that are under way.
    public func stop() {
        listener.cancel()
        for connection in lock.withLock({ Array(connections.values) }) { connection.cancel() }
    }

    // MARK: - Connections

    private func accept(_ connection: NWConnection) {
        let id = ObjectIdentifier(connection)
        let isAccepted = lock.withLock {
            guard connections.count < Self.maximumConnections else { return false }
            connections[id] = connection
            return true
        }
        guard isAccepted else { return connection.cancel() }
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed: connection.cancel()
            case .cancelled:
                self?.lock.withLock { self?.connections[id] = nil }
                connection.stateUpdateHandler = nil
            default: break
            }
        }
        connection.start(queue: queue)
        receive(connection, parser: HTTPRequestParser(), timeout: timeout(for: connection))
    }

    private func timeout(for connection: NWConnection) -> DispatchWorkItem {
        let item = DispatchWorkItem { connection.cancel() }
        queue.asyncAfter(deadline: .now() + Self.idleSeconds, execute: item)
        return item
    }

    private func receive(_ connection: NWConnection, parser: HTTPRequestParser, timeout: DispatchWorkItem) {
        nonisolated(unsafe) let timeout = timeout
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            var parser = parser
            guard let self else { return connection.cancel() }
            switch data.map({ parser.add($0) }) ?? .incomplete {
            case let .complete(request):
                timeout.cancel()
                answer(request, on: connection)
            case let .refused(status):
                timeout.cancel()
                send(Self.head(status, ["Content-Length": "0"]), on: connection)
            case .incomplete:
                if isComplete || error != nil {
                    timeout.cancel()
                    connection.cancel()
                } else {
                    receive(connection, parser: parser, timeout: timeout)
                }
            }
        }
    }

    private func answer(_ request: WebhookRequest, on connection: NWConnection) {
        let app = lock.withLock { self.app }
        let path = request.path.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)[0]
        let isHead = request.method == "HEAD"
        guard request.method == "GET" || isHead else { return send(Self.head(405, ["Content-Length": "0"]), on: connection) }
        switch path {
        case self.path, self.path.dropLast():
            let page = Data(DownloadPage.html(app, link: self.path + "app.apk").utf8)
            let head = Self.head(200, ["Content-Type": "text/html; charset=utf-8", "Content-Length": "\(page.count)"])
            send(isHead ? head : head + page, on: connection)
        case self.path + "app.apk": sendFile(of: app, request, on: connection)
        default: send(Self.head(404, ["Content-Length": "0"]), on: connection)
        }
    }

    private func sendFile(of app: SharedApp, _ request: WebhookRequest, on connection: NWConnection) {
        guard let file = try? FileHandle(forReadingFrom: app.file) else { return send(Self.head(404, ["Content-Length": "0"]), on: connection) }
        let tag = "\"\(app.file.deletingLastPathComponent().lastPathComponent)\""
        var headers = [
            "Content-Type": "application/vnd.android.package-archive", "Content-Disposition": "attachment; filename=\"\(app.fileName)\"",
            "Accept-Ranges": "bytes", "ETag": tag,
        ]
        // A phone that lost the connection goes on where it stopped, but only in the same file.
        var range = 0..<app.size
        var status = 200
        if let text = request.header("Range"), request.header("If-Range").map({ $0 == tag }) ?? true {
            switch Self.range(text, size: app.size) {
            case .whole: break
            case let .part(part):
                (range, status) = (part, 206)
                headers["Content-Range"] = "bytes \(part.lowerBound)-\(part.upperBound - 1)/\(app.size)"
            case .impossible:
                return send(Self.head(416, ["Content-Length": "0", "Content-Range": "bytes */\(app.size)"]), on: connection)
            }
        }
        headers["Content-Length"] = "\(range.count)"
        let head = Self.head(status, headers)
        guard request.method != "HEAD" else { return send(head, on: connection) }
        guard (try? file.seek(toOffset: UInt64(range.lowerBound))) != nil else { return connection.cancel() }
        let (count, reachesEnd) = (range.count, range.upperBound == app.size)
        connection.send(content: head, completion: .contentProcessed { [weak self] error in
            guard error == nil, let self else { return connection.cancel() }
            sendRest(of: file, count: count, reachesEnd: reachesEnd, on: connection)
        })
    }

    /// One piece after the other, so a large app never fills the memory.
    private func sendRest(of file: FileHandle, count: Int, reachesEnd: Bool, on connection: NWConnection) {
        guard let data = try? file.read(upToCount: min(count, Self.chunk)), !data.isEmpty else { return connection.cancel() }
        let isLast = data.count == count
        nonisolated(unsafe) let timeout = timeout(for: connection)
        connection.send(content: data, contentContext: isLast ? .finalMessage : .defaultMessage, isComplete: true, completion: .contentProcessed { [weak self] error in
            timeout.cancel()
            guard error == nil, let self else { return connection.cancel() }
            guard isLast else { return sendRest(of: file, count: count - data.count, reachesEnd: reachesEnd, on: connection) }
            if reachesEnd { report(.downloaded) }
            close(connection)
        })
    }

    private func send(_ data: Data, on connection: NWConnection) {
        connection.send(content: data, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { [weak self] _ in self?.close(connection) })
    }

    /// Waits until the phone has everything. Ending at once could cut off the last bytes.
    private func close(_ connection: NWConnection) {
        nonisolated(unsafe) let timeout = timeout(for: connection)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1024) { _, _, _, _ in
            timeout.cancel()
            connection.cancel()
        }
    }

    // MARK: - HTTP

    enum ByteRange: Equatable {
        case whole
        case part(Range<Int64>)
        case impossible
    }

    /// `bytes=100-`, `bytes=100-199` or `bytes=-50`. Several ranges at once are answered with the whole file.
    static func range(_ text: String, size: Int64) -> ByteRange {
        guard let match = text.wholeMatch(of: /bytes=(\d{0,18})-(\d{0,18})/) else { return .whole }
        let (first, last) = (Int64(match.output.1), Int64(match.output.2))
        switch (first, last) {
        case let (first?, last?): return first > last ? .whole : first < size ? .part(first..<min(last + 1, size)) : .impossible
        case let (first?, nil): return first < size ? .part(first..<size) : .impossible
        case let (nil, count?): return count > 0 && size > 0 ? .part(max(0, size - count)..<size) : .impossible
        case (nil, nil): return .whole
        }
    }

    private static func head(_ status: Int, _ headers: [String: String]) -> Data {
        let reason = HTTPURLResponse.localizedString(forStatusCode: status).capitalized
        // Cloudflare keeps files with this ending unless it is told not to.
        let all = headers.merging(["Connection": "close", "Cache-Control": "no-store", "X-Robots-Tag": "noindex", "Referrer-Policy": "no-referrer"]) { $1 }
        return Data(("HTTP/1.1 \(status) \(reason)\r\n" + all.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)\r\n" }.joined() + "\r\n").utf8)
    }
}

/// The page a phone opens after scanning the code. Needs nothing from the internet.
enum DownloadPage {
    static func html(_ app: SharedApp, link: String) -> String {
        let size = ByteCountFormatter.string(fromByteCount: app.size, countStyle: .file)
        let date = app.date.formatted(date: .abbreviated, time: .shortened)
        return """
        <!DOCTYPE html>
        <html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(escaped(app.name))</title>
        <style>
        :root{color-scheme:light dark}
        body{font:17px/1.5 system-ui,sans-serif;max-width:26rem;margin:0 auto;padding:3rem 1.25rem}
        h1{font-size:1.75rem;line-height:1.2;margin:0;overflow-wrap:anywhere}
        p.about{opacity:.7;margin:.4rem 0 2rem}
        a.get{display:block;text-align:center;padding:1rem;border-radius:.8rem;background:#0b63ce;color:#fff;text-decoration:none;font-weight:600}
        ol{padding-left:1.25rem;margin:2rem 0}li{margin:.5rem 0}
        #apple{display:none;margin:0 0 1.5rem;padding:1rem;border-radius:.8rem;border:1px solid}
        </style></head><body>
        <h1>\(escaped(app.name))</h1>
        <p class="about">Version \(escaped(app.version)) · \(escaped(size))<br>Built \(escaped(date))</p>
        <p id="apple">This app is for Android. It cannot be installed on an iPhone or iPad.</p>
        <a class="get" href="\(link)">Download</a>
        <ol><li>Open the file when the download is done.</li>
        <li>If Android asks, allow your browser to install apps.</li>
        <li>Tap <b>Install</b>, then <b>Open</b>.</li></ol>
        <script>if(/iPhone|iPad/.test(navigator.userAgent))document.getElementById("apple").style.display="block"</script>
        </body></html>
        """
    }

    static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
}
