// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreMedia

/// Converts capture times to positions in the finished video, leaving out pauses.
struct RecordingTimeline: Sendable {
    private var start: CMTime?
    private var pausedSince: CMTime?
    private var lastResume: CMTime?
    private var pausedTotal = CMTime.zero

    var hasStarted: Bool { start != nil }
    var isPaused: Bool { pausedSince != nil }

    mutating func begin(at time: CMTime) {
        if start == nil { start = time }
    }

    mutating func pause(at time: CMTime) {
        if pausedSince == nil { pausedSince = time }
    }

    mutating func resume(at time: CMTime) {
        guard let pausedSince else { return }
        // A pause before the first frame has nothing to subtract from.
        if let start, time > pausedSince { pausedTotal = pausedTotal + (time - max(pausedSince, start)) }
        self.pausedSince = nil
        lastResume = time
    }

    /// Position in the video, or nil for samples captured before the start or during a pause.
    func position(of time: CMTime) -> CMTime? {
        guard let start, time >= start else { return nil }
        if let pausedSince, time >= pausedSince { return nil }
        if let lastResume, time < lastResume { return nil }
        return time - start - pausedTotal
    }

    /// Length of the video at `time`. Stands still during a pause.
    func duration(at time: CMTime) -> CMTime {
        guard let start else { return .zero }
        let end = pausedSince.map { min($0, time) } ?? time
        return max(.zero, end - start - pausedTotal)
    }
}
