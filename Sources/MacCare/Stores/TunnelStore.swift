// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import MacCareCore
import Observation

/// Links that make a server on this Mac reachable from the internet.
/// Nothing is shared until the user asks for it, and every link ends when MacCare quits.
@MainActor
@Observable
final class TunnelStore {
    enum Link: Equatable {
        case starting
        case ready(URL)
    }

    private(set) var links: [Int: Link] = [:]
    /// Why the link of a port ended or could not be created.
    private(set) var problems: [Int: String] = [:]

    @ObservationIgnored private var running: [Int: (id: UUID, task: Task<Void, Never>)] = [:]

    /// Looked up each time, so installing the tool needs no restart.
    var isInstalled: Bool { TunnelClient().isInstalled }
    var count: Int { links.count }

    /// Goes on when the page is closed, until it is stopped.
    func start(port: Int) {
        guard running[port] == nil, (1...65_535).contains(port) else { return }
        let id = UUID()
        problems[port] = nil
        links[port] = .starting
        let task = Task {
            for await event in TunnelClient().open(port: port) {
                guard running[port]?.id == id else { return }
                switch event {
                case let .ready(address): links[port] = .ready(address)
                case let .ended(reason): problems[port] = reason
                }
            }
            // Stopping already cleared the port, and a new link may have taken its place.
            guard running[port]?.id == id else { return }
            running[port] = nil
            links[port] = nil
        }
        running[port] = (id, task)
    }

    func stop(port: Int) {
        running.removeValue(forKey: port)?.task.cancel()
        links[port] = nil
        problems[port] = nil
    }

    func stopAll() {
        for port in Array(running.keys) { stop(port: port) }
    }
}
