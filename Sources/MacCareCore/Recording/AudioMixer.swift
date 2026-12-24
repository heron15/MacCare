// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

/// Mixes microphone and computer sound into one stereo track, so every player plays both.
/// Gaps are filled with silence, which keeps sound and picture in sync.
struct AudioMixer {
    enum Source: Hashable, Sendable { case system, microphone }

    static let sampleRate = 48_000
    static let channels = 2
    /// How long to wait for a source that has stopped delivering.
    private static let maximumWait = Int64(sampleRate / 2)
    /// Small timing differences between packets are ignored, as correcting them would click.
    private static let jitter = Int64(sampleRate / 50)

    private let sources: Set<Source>
    private var samples: [Float] = []
    /// Frame position of the first sample in `samples`.
    private var base: Int64 = 0
    private var ends: [Source: Int64] = [:]

    init(sources: Set<Source>) {
        self.sources = sources
    }

    /// Adds interleaved stereo samples starting at `frame`.
    mutating func add(_ new: [Float], at frame: Int64, from source: Source) {
        var position = frame
        if let end = ends[source], abs(end - frame) <= Self.jitter { position = end }
        let frames = Int64(new.count / Self.channels)
        ends[source] = max(ends[source] ?? 0, position + frames)

        let skipped = max(0, base - position)
        guard skipped < frames else { return }
        let offset = Int(position + skipped - base) * Self.channels
        let count = Int(frames - skipped) * Self.channels
        if samples.count < offset + count {
            samples.append(contentsOf: repeatElement(0, count: offset + count - samples.count))
        }
        let first = Int(skipped) * Self.channels
        for index in 0..<count { samples[offset + index] += new[first + index] }
    }

    /// Returns finished audio that no source will add to any more.
    mutating func takeReady() -> (frame: Int64, samples: [Float])? {
        let slowest = sources.map { ends[$0] ?? 0 }.min() ?? 0
        let fastest = ends.values.max() ?? 0
        return take(until: max(slowest, fastest - Self.maximumWait))
    }

    /// Returns everything up to `end`, padded with silence.
    mutating func finish(at end: Int64) -> (frame: Int64, samples: [Float])? {
        let missing = Int(max(0, end - base)) * Self.channels - samples.count
        if missing > 0 { samples.append(contentsOf: repeatElement(0, count: missing)) }
        return take(until: end)
    }

    private mutating func take(until end: Int64) -> (frame: Int64, samples: [Float])? {
        let count = min(Int(end - base) * Self.channels, samples.count)
        guard count > 0 else { return nil }
        let ready = samples.prefix(count).map { min(max($0, -1), 1) }
        samples.removeFirst(count)
        defer { base += Int64(count / Self.channels) }
        return (base, ready)
    }
}
