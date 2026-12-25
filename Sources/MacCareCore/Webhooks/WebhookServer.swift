// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Network

/// Small web server that only programs on this Mac can reach. It answers every request and reports it.
public final class WebhookServer: Sendable {
    public enum Event: Sendable {
        case started
        case received(WebhookRequest)
        case failed(String)
    }

    private static let maximumConnections = 50
    private static let idleSeconds = 30.0

    private let queue = DispatchQueue(label: "local.maccare.webhooks")
    private let listener: NWListener

    /// Starts right away. The stream ends when the server stops, and stopping the stream stops the server.
    public static func run(port: UInt16, status: Int) -> AsyncStream<Event> {
        AsyncStream(bufferingPolicy: .bufferingNewest(200)) { continuation in
            do {
                let server = try WebhookServer(port: port, status: status) { continuation.yield($0) } onEnd: { continuation.finish() }
                continuation.onTermination = { _ in server.listener.cancel() }
            } catch {
                continuation.yield(.failed("Port \(port) cannot be used."))
                continuation.finish()
            }
        }
    }

    private init(port: UInt16, status: Int, report: @escaping @Sendable (Event) -> Void, onEnd: @escaping @Sendable () -> Void) throws {
        guard let port = NWEndpoint.Port(rawValue: port) else { throw TextToolError("The port is not valid.") }
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        // Only this Mac can connect, so macOS does not ask to open the firewall.
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: port)
        listener = try NWListener(using: parameters)
        listener.newConnectionLimit = NWListener.InfiniteConnectionLimit
        listener.stateUpdateHandler = { [listener] state in
            switch state {
            case .ready: report(.started)
            case let .failed(error), let .waiting(error):
                let isTaken = error == .posix(.EADDRINUSE)
                report(.failed(isTaken ? "Port \(port) is used by another program. Choose a different one." : error.localizedDescription))
                listener.cancel()
            case .cancelled: onEnd()
            default: break
            }
        }
        let open = OpenConnections(limit: Self.maximumConnections)
        listener.newConnectionHandler = { [queue] connection in
            guard open.add() else { return connection.cancel() }
            connection.stateUpdateHandler = { state in
                switch state {
                case .failed: connection.cancel()
                case .cancelled:
                    open.remove()
                    connection.stateUpdateHandler = nil
                default: break
                }
            }
            connection.start(queue: queue)
            let timeout = DispatchWorkItem { connection.cancel() }
            queue.asyncAfter(deadline: .now() + Self.idleSeconds, execute: timeout)
            Self.read(connection, parser: HTTPRequestParser(), status: status, timeout: timeout, report: report)
        }
        listener.start(queue: queue)
    }

    private static func read(
        _ connection: NWConnection, parser: HTTPRequestParser, status: Int, timeout: DispatchWorkItem, report: @escaping @Sendable (Event) -> Void
    ) {
        nonisolated(unsafe) let timeout = timeout
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, isComplete, error in
            var parser = parser
            switch data.map({ parser.add($0) }) ?? .incomplete {
            case let .complete(request):
                timeout.cancel()
                report(.received(request))
                answer(connection, status: status)
            case let .refused(code):
                timeout.cancel()
                answer(connection, status: code)
            case .incomplete:
                if isComplete || error != nil {
                    timeout.cancel()
                    connection.cancel()
                } else {
                    read(connection, parser: parser, status: status, timeout: timeout, report: report)
                }
            }
        }
    }

    private static func answer(_ connection: NWConnection, status: Int) {
        let body = status == 204 ? "" : "{\"received\":\(status < 400)}"
        let reason = HTTPURLResponse.localizedString(forStatusCode: status).capitalized
        let text = "HTTP/1.1 \(status) \(reason)\r\nContent-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
        connection.send(content: Data(text.utf8), contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in connection.cancel() })
    }
}

/// Counts connections, so a runaway program cannot fill the memory.
private final class OpenConnections: @unchecked Sendable {
    private let limit: Int
    private let lock = NSLock()
    private var count = 0

    init(limit: Int) { self.limit = limit }

    func add() -> Bool {
        lock.withLock {
            guard count < limit else { return false }
            count += 1
            return true
        }
    }

    func remove() { lock.withLock { count -= 1 } }
}
