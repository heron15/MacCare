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
    enum NameState: Equatable {
        case known, missing
        /// The network does not let this Mac ask.
        case unclear
    }

    /// How long the name of a new link may take to exist before it counts as failed.
    private static let secondsToWait = 90.0
    /// Without an answer from the name server, the link is shown after this long.
    private static let secondsUnclear = 10.0

    let executable: String?
    var nameState: @Sendable (_ host: String) -> NameState = { Self.askNameServer(for: $0) }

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
                var naming: Task<Void, Never>?
                defer { naming?.cancel() }
                for await event in CommandStream.run(executable, Self.arguments(port: port), endsWithApp: true) {
                    switch event {
                    case let .line(line):
                        if address == nil { address = Self.address(in: line) }
                        // The address is printed first. It only works once a connection to Cloudflare is there.
                        if !isReady, let address, line.contains("Registered tunnel connection") {
                            isReady = true
                            naming = Task {
                                let exists = await waitForName(of: address)
                                guard !Task.isCancelled else { return }
                                guard !exists else { continuation.yield(.ready(address)); return }
                                continuation.yield(.ended("Cloudflare made a link, but it does not work yet. This is a problem at Cloudflare. Try again in a few minutes."))
                                continuation.finish()
                            }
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

    /// `cloudflared` reports a new link before its name exists. A phone or browser that opens it too early is told
    /// that there is no such site and remembers that for a while, so the link is only shown once it works.
    private func waitForName(of address: URL) async -> Bool {
        guard let host = address.host() else { return false }
        let start = Date.now
        var hasAnswer = false
        while !Task.isCancelled {
            let state = (try? await inBackground { [nameState] in nameState(host) }) ?? .unclear
            let seconds = Date.now.timeIntervalSince(start)
            if state == .missing { hasAnswer = true }
            // One question that got lost does not count, only a network that never lets this Mac ask.
            if state == .known || !hasAnswer && seconds > Self.secondsUnclear { return true }
            if seconds > Self.secondsToWait { return false }
            try? await Task.sleep(for: .seconds(1))
        }
        return false
    }

    /// Asks Cloudflare's own name server. The usual one of the network would remember a "no".
    private static func askNameServer(for host: String) -> NameState {
        func ask(_ arguments: [String]) -> String? { try? CommandRunner.run("/usr/bin/dig", ["+short", "+time=2", "+tries=1"] + arguments, timeout: 6) }
        guard let server = ask(["NS", "trycloudflare.com"])?.split(whereSeparator: \.isNewline).first(where: { !$0.hasPrefix(";") }),
              let answer = ask(["A", host, "@" + server]), !answer.contains(";;") else { return .unclear }
        return answer.contains { $0.isNumber } ? .known : .missing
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
