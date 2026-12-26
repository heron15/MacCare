// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Recognizes a quick back and forth movement of the pointer, in any direction.
public struct ShakeDetector: Sendable {
    /// Shorter movements are a hand that is not quite still.
    static let minimumStroke: CGFloat = 25
    static let turns = 3
    static let duration: TimeInterval = 0.9

    private var horizontal = Axis()
    private var vertical = Axis()

    public init() {}

    /// Returns true when this movement completes a shake.
    public mutating func add(_ point: CGPoint, at time: TimeInterval) -> Bool {
        let isShake = [horizontal.add(point.x, at: time), vertical.add(point.y, at: time)].contains(true)
        if isShake { self = ShakeDetector() }
        return isShake
    }

    private struct Axis {
        /// The furthest point in the current direction.
        private var furthest: CGFloat?
        private var direction: CGFloat = 0
        private var turns: [TimeInterval] = []

        mutating func add(_ value: CGFloat, at time: TimeInterval) -> Bool {
            guard let last = furthest else {
                furthest = value
                return false
            }
            let distance = value - last
            if distance * direction > 0 {
                furthest = value
            } else if abs(distance) >= ShakeDetector.minimumStroke {
                if direction != 0 { turns.append(time) }
                direction = distance.sign == .minus ? -1 : 1
                furthest = value
            }
            turns.removeAll { time - $0 > ShakeDetector.duration }
            return turns.count >= ShakeDetector.turns
        }
    }
}
