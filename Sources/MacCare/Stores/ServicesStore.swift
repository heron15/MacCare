// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import Observation

/// Homebrew services and Docker containers. Reads them only while the page is visible.
@MainActor
@Observable
final class ServicesStore {
    private(set) var list = ServiceList()
    private(set) var hasLoaded = false
    /// Services and containers with an action in progress.
    private(set) var busy: Set<String> = []
    private(set) var problems: [String: String] = [:]

    @ObservationIgnored private let services = LocalServices()
    @ObservationIgnored private let docker = DockerService()

    func watch() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(10), tolerance: .seconds(2))
        }
    }

    func refresh() async {
        let new = await services.list()
        guard !Task.isCancelled else { return }
        if new != list { list = new }
        hasLoaded = true
    }

    func perform(_ action: ServiceAction, on service: BackgroundService) async {
        await perform(id: service.id, done: Self.message(action, service.name)) { try await $0.perform(action, on: service) }
    }

    func perform(_ action: ServiceAction, on container: DockerContainer) async {
        await perform(id: container.id, done: Self.message(action, container.name)) { try await $0.perform(action, on: container) }
    }

    func openDocker() async {
        if await !docker.openApp() { Toast.shared.show("Docker could not be opened", icon: .symbol("exclamationmark.triangle")) }
    }

    private func perform(id: String, done: String, _ action: (LocalServices) async throws -> Void) async {
        guard busy.insert(id).inserted else { return }
        defer { busy.remove(id) }
        problems[id] = nil
        do {
            try await action(services)
            Toast.shared.show(done)
        } catch {
            problems[id] = error.localizedDescription
        }
        await refresh()
    }

    private static func message(_ action: ServiceAction, _ name: String) -> String {
        switch action {
        case .start: "\(name) started"
        case .stop: "\(name) stopped"
        case .restart: "\(name) restarted"
        }
    }
}
