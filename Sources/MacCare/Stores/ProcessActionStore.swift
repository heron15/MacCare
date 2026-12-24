// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import Observation
import os

struct TerminationRequest: Identifiable {
    let group: ProcessGroup
    let mode: TerminationMode

    var id: String { group.id }
}

/// Stops processes. Every request must be confirmed by the user first.
@MainActor
@Observable
final class ProcessActionStore {
    struct Message: Identifiable {
        let id = UUID()
        let title: String
        let detail: String
    }

    var pending: TerminationRequest?
    var message: Message?
    private(set) var stopping: Set<ProcessGroup.ID> = []

    @ObservationIgnored private let log = Logger(subsystem: "local.maccare.app", category: "processes")
    @ObservationIgnored private let terminator: ProcessTerminator
    @ObservationIgnored private let onFinish: () async -> Void

    init(terminator: ProcessTerminator = ProcessTerminator(), onFinish: @escaping () async -> Void) {
        self.terminator = terminator
        self.onFinish = onFinish
    }

    func request(_ mode: TerminationMode, for group: ProcessGroup) {
        guard !group.protection.isProtected, !stopping.contains(group.id) else { return }
        // Buttons in the confirmation ignore the first click while another app is in front.
        NSApp.activate()
        pending = TerminationRequest(group: group, mode: mode)
    }

    func confirm(_ request: TerminationRequest) async {
        let group = request.group
        pending = nil
        stopping.insert(group.id)
        defer { stopping.remove(group.id) }
        do {
            let result = try await terminator.terminate(group, mode: request.mode)
            log.notice("Stop \(group.name, privacy: .public): \(String(describing: result), privacy: .public)")
            if result == .stillRunning {
                message = Message(
                    title: "\(group.name) is still running",
                    detail: group.canForceQuit
                        ? "It may be waiting for you to save something. If it does not respond, use Force Quit."
                        : "It may need more time to shut down safely."
                )
            }
        } catch {
            log.error("Stop \(group.name, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            message = Message(title: "Could not stop \(group.name)", detail: error.localizedDescription)
        }
        await onFinish()
    }
}
