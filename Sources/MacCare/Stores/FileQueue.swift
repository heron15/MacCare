// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Observation

/// Files that are converted one after another, so many large files need little memory.
@MainActor
@Observable
final class FileQueue<Output: Sendable> {
    struct Entry: Identifiable {
        enum State {
            case waiting, working
            case done(Output)
            case failed(String)
        }

        let id = UUID()
        let file: URL
        var state = State.waiting

        var isWaiting: Bool { if case .waiting = state { true } else { false } }
        var output: Output? { if case let .done(output) = state { output } else { nil } }
        var hasFailed: Bool { if case .failed = state { true } else { false } }
    }

    private(set) var entries: [Entry] = []
    private(set) var isWorking = false
    @ObservationIgnored private var work: Task<Void, Never>?

    /// Folders are ignored.
    func add(_ files: [URL]) { entries += files.filter { !$0.hasDirectoryPath }.map { Entry(file: $0) } }

    func remove(_ id: Entry.ID) {
        if !isWorking { entries.removeAll { $0.id == id } }
    }

    /// Converts what is waiting. `convert` reads the options for each file, so a change applies to the files that are left.
    func start(_ convert: @escaping (URL) async throws -> Output) {
        guard !isWorking, entries.contains(where: \.isWaiting) else { return }
        isWorking = true
        work = Task {
            while !Task.isCancelled, let entry = entries.first(where: \.isWaiting) {
                set(.working, for: entry.id)
                let state: Entry.State
                do { state = .done(try await convert(entry.file)) } catch { state = .failed(error.localizedDescription) }
                if Task.isCancelled { return }
                set(state, for: entry.id)
            }
            isWorking = false
        }
    }

    /// Converts files again that failed, or all of them when none is left.
    func restart(_ convert: @escaping (URL) async throws -> Output) {
        guard !isWorking else { return }
        let repeated = entries.filter { $0.isWaiting || $0.hasFailed }
        for entry in repeated.isEmpty ? entries : repeated { set(.waiting, for: entry.id) }
        start(convert)
    }

    /// The file in progress waits again. Finished ones stay.
    func stop() {
        work?.cancel()
        isWorking = false
        for entry in entries { if case .working = entry.state { set(.waiting, for: entry.id) } }
    }

    func clear() {
        stop()
        entries = []
    }

    private func set(_ state: Entry.State, for id: Entry.ID) {
        if let index = entries.firstIndex(where: { $0.id == id }) { entries[index].state = state }
    }
}
