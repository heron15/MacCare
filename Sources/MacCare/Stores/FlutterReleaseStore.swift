// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import MacCareCore
import Observation

/// Version, builds and signing keys of the Flutter app that is open in Projects. Reads it only while it is visible.
@MainActor
@Observable
final class FlutterReleaseStore {
    private(set) var info = FlutterProjectInfo()
    private(set) var keys: [SigningKey] = []
    private(set) var isReadingKeys = false
    private(set) var problem: String?
    private(set) var keyProblem: String?
    /// Folder of the open app.
    private(set) var path: String?

    @ObservationIgnored private let reader = FlutterReleaseReader()

    var canReadKeys: Bool { reader.canReadKeys }

    /// Follows one app, so a finished build shows up by itself.
    func watch(_ path: String) async {
        while !Task.isCancelled {
            // A page that is already gone can start late, so the one that is still there takes over in every round.
            if path != self.path { reset(to: path) }
            await refresh()
            try? await Task.sleep(for: .seconds(5), tolerance: .seconds(1))
        }
    }

    private func refresh() async {
        guard let path else { return }
        let new = await reader.info(of: path)
        guard !Task.isCancelled, path == self.path else { return }
        if new != info { info = new }
    }

    func raise(_ part: PubspecVersion.Part) async {
        guard let path else { return }
        do {
            let version = try await reader.raise(part, in: path)
            guard path == self.path else { return }
            problem = nil
            Toast.shared.show("\((path as NSString).lastPathComponent) is now \(version.description)")
        } catch {
            if path == self.path { problem = error.localizedDescription }
        }
        await refresh()
    }

    /// In Terminal, so the user sees what Flutter says and can answer its questions.
    func build(_ kind: FlutterArtifact.Kind) {
        guard let path else { return }
        Terminal.open(at: path, command: kind.command)
    }

    func readKeys() async {
        guard let path, !isReadingKeys else { return }
        isReadingKeys = true
        defer { isReadingKeys = false }
        do {
            let found = try await reader.keys(of: path)
            guard path == self.path else { return }
            keys = found
            keyProblem = found.isEmpty ? "No signing key found. The debug key appears after the first Android build." : nil
        } catch {
            if path == self.path { keyProblem = error.localizedDescription }
        }
    }

    private func reset(to path: String) {
        self.path = path
        info = FlutterProjectInfo()
        keys = []
        problem = nil
        keyProblem = nil
    }
}
