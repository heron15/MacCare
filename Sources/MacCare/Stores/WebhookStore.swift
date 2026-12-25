// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import Observation

/// Requests received by the local server. Kept in memory only.
@MainActor
@Observable
final class WebhookStore {
    private struct Settings: Codable {
        var port = 8787
        var status = 200
    }

    private static let preference = Preference(key: "webhooks.settings", defaultValue: Settings())
    private static let maximumRequests = 100
    private static let maximumBytes = 20_000_000

    private(set) var requests: [WebhookRequest] = []
    private(set) var isRunning = false
    private(set) var problem: String?
    var selection: WebhookRequest.ID?
    var port: Int { didSet { save() } }
    /// HTTP status sent back to the caller.
    var status: Int { didSet { save() } }

    @ObservationIgnored private var server: Task<Void, Never>?

    init() {
        let settings = Self.preference.load()
        port = settings.port
        status = settings.status
    }

    var address: String { "http://127.0.0.1:\(port)" }
    var isPortValid: Bool { (1024...65_535).contains(port) }
    var selected: WebhookRequest? { requests.first { $0.id == selection } }

    /// Goes on when the page is closed, until it is stopped.
    func start() {
        guard server == nil, isPortValid, let port = UInt16(exactly: port) else { return }
        problem = nil
        server = Task { [status] in
            for await event in WebhookServer.run(port: port, status: status) {
                switch event {
                case .started: isRunning = true
                case let .received(request): add(request)
                case let .failed(message): problem = message
                }
            }
            isRunning = false
            server = nil
        }
    }

    func stop() { server?.cancel() }

    func clear() {
        requests = []
        selection = nil
    }

    private func add(_ request: WebhookRequest) {
        requests.insert(request, at: 0)
        // The oldest ones make room, so the memory stays small however long it runs.
        var bytes = 0
        let kept = requests.prefix(Self.maximumRequests).prefix { bytes += $0.body.count; return bytes <= Self.maximumBytes }
        requests = Array(kept)
        if selected == nil { selection = request.id }
    }

    private func save() { Self.preference.save(Settings(port: port, status: status)) }
}
