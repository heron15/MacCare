// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public enum TunnelEvent: Sendable, Equatable {
    /// The address anyone on the internet can open.
    case ready(URL)
    /// The tunnel is gone, with the reason when it ended by itself.
    case ended(String?)
}

/// Gives a server on this Mac an address on the internet, with Cloudflare's `cloudflared`.
/// Uses a quick tunnel, which needs no account and gets a new random address every time.
public struct TunnelClient: Sendable {
    let executable: String?

    public init() { self.init(executable: InstalledTool.path(of: "cloudflared")) }

    init(executable: String?) { self.executable = executable }

    public var isInstalled: Bool { executable != nil }

    /// The tunnel stays open until the stream is no longer read.
    public func open(port: Int) -> AsyncStream<TunnelEvent> {
        AsyncStream { continuation in
            guard let executable else {
                continuation.yield(.ended("cloudflared is not installed."))
                continuation.finish()
                return
            }
            let task = Task {
                var address: URL?
                var isReady = false
                var problem: String?
                for await event in CommandStream.run(executable, Self.arguments(port: port), endsWithApp: true) {
                    switch event {
                    case let .line(line):
                        if address == nil { address = Self.address(in: line) }
                        // The address is printed first. It only works once a connection to Cloudflare is there.
                        if !isReady, let address, line.contains("Registered tunnel connection") {
                            isReady = true
                            continuation.yield(.ready(address))
                        } else if let text = Self.problem(in: line) {
                            problem = text
                        }
                    case .ended:
                        continuation.yield(.ended(problem ?? (isReady ? "The connection to Cloudflare ended." : "cloudflared stopped before the link was ready.")))
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Development servers such as Vite refuse requests for a name they do not know, so they are asked as `localhost`.
    static func arguments(port: Int) -> [String] {
        ["tunnel", "--no-autoupdate", "--url", "http://localhost:\(port)", "--http-host-header", "localhost:\(port)"]
    }

    static func address(in line: String) -> URL? {
        line.firstMatch(of: /https:\/\/[a-z0-9-]+\.trycloudflare\.com/).flatMap { URL(string: String($0.output)) }
    }

    /// What `cloudflared` wrote after `ERR` in a line such as `2026-12-26T10:00:00Z ERR failed to request quick Tunnel`.
    static func problem(in line: String) -> String? {
        line.firstMatch(of: /\s(?:ERR|FTL)\s+(.+)$/).map { String($0.output.1.prefix(240)) }
    }
}
