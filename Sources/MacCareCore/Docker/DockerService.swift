// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import Foundation

/// Finds and removes Docker data that can be recreated.
public struct DockerService: Sendable {
    /// Created for every operation, because Docker may start or stop at any time.
    let makeClient: @Sendable () -> DockerClient

    init(makeClient: @escaping @Sendable () -> DockerClient) {
        self.makeClient = makeClient
    }

    public init() {
        self.init { DockerClient(homeDirectory: NSHomeDirectory()) }
    }

    public func state() async -> DockerState {
        await Task.detached { makeClient().state }.value
    }

    /// Opens Docker Desktop or OrbStack. Returns false if neither is installed.
    @MainActor
    public func openApp() async -> Bool {
        let workspace = NSWorkspace.shared
        let url = ["com.docker.docker", "dev.kdrag0n.MacVirt"].lazy
            .compactMap { workspace.urlForApplication(withBundleIdentifier: $0) }.first
        guard let url else { return false }
        return (try? await workspace.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())) != nil
    }

    /// Reads usage and lists what can be removed. Changes nothing.
    public func scan() async throws -> DockerReport {
        try await Task.detached {
            let client = makeClient()
            let usage = try client.usage()
            var junk: [DockerJunk] = []
            if let cache = usage.first(where: { $0.kind == .buildCache }), cache.reclaimable > 0 {
                junk.append(.buildCache(size: cache.reclaimable))
            }
            junk += try client.unusedImages().sorted { $0.size > $1.size }
            return DockerReport(usage: usage, junk: junk)
        }.value
    }

    /// Removes items one by one. A failure is recorded and does not stop the rest.
    public func remove(_ items: [DockerJunk]) async -> CleanupReport {
        await Task.detached {
            let client = makeClient()
            var report = CleanupReport()
            for item in items {
                do {
                    try remove(item, client: client)
                    report.removedPaths.insert(item.id)
                    report.freedBytes += item.size
                } catch let error as DockerError {
                    report.failures.append(.init(path: item.id, message: error.localizedDescription))
                } catch {
                    report.failures.append(.init(path: item.id, message: DockerError.refused.localizedDescription))
                }
            }
            return report
        }.value
    }

    private func remove(_ item: DockerJunk, client: DockerClient) throws {
        switch item {
        case .buildCache:
            try client.pruneBuildCache()
        case let .image(reference, _, _):
            // A container may have started using the image since the scan.
            guard try client.unusedImages().contains(where: { $0.id == item.id }) else { throw DockerError.noLongerUnused }
            try client.removeImage(reference)
        }
    }
}
