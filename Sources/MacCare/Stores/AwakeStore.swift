// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import MacCareCore
import Observation

/// Keeps the Mac awake for a while.
@MainActor
@Observable
final class AwakeStore {
    private static let displayPreference = Preference(key: "awake.display", defaultValue: false)

    private(set) var isActive = false
    /// Nil while active means until it is turned off.
    private(set) var end: Date?
    private(set) var problem: String?
    var keepsDisplayOn: Bool {
        didSet {
            Self.displayPreference.save(keepsDisplayOn)
            if isActive { isActive = blocker.start(keepsDisplayOn: keepsDisplayOn) }
        }
    }

    @ObservationIgnored private let blocker = SleepBlocker()
    @ObservationIgnored private var timer: Task<Void, Never>?

    init() { keepsDisplayOn = Self.displayPreference.load() }

    func start(for duration: Duration?) {
        timer?.cancel()
        timer = nil
        isActive = blocker.start(keepsDisplayOn: keepsDisplayOn)
        problem = isActive ? nil : "macOS refused the request."
        end = isActive ? duration.map { Date.now.addingTimeInterval($0 / .seconds(1)) } : nil
        guard isActive, let duration else { return }
        timer = Task { [weak self] in
            try? await Task.sleep(for: duration)
            if !Task.isCancelled { self?.stop() }
        }
    }

    func stop() {
        timer?.cancel()
        timer = nil
        blocker.stop()
        isActive = false
        end = nil
    }
}
