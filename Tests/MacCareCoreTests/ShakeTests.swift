// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import MacCareCore

struct ShakeTests {
    /// Moves through the points in small steps and says whether that was a shake.
    private func shakes(_ stops: [CGPoint], strokeTime: TimeInterval) -> Bool {
        var detector = ShakeDetector()
        var time: TimeInterval = 100
        var found = false
        for (start, end) in zip(stops, stops.dropFirst()) {
            for step in 1...10 {
                let part = CGFloat(step) / 10
                time += strokeTime / 10
                found = detector.add(CGPoint(x: start.x + (end.x - start.x) * part, y: start.y + (end.y - start.y) * part), at: time) || found
            }
        }
        return found
    }

    private func zigzag(_ width: CGFloat, isVertical: Bool = false) -> [CGPoint] {
        (0..<6).map { index in
            let offset = index.isMultiple(of: 2) ? 0 : width
            return isVertical ? CGPoint(x: 500, y: 300 + offset) : CGPoint(x: 500 + offset, y: 300)
        }
    }

    @Test func findsAShake() {
        #expect(shakes(zigzag(60), strokeTime: 0.12))
        #expect(shakes(zigzag(60, isVertical: true), strokeTime: 0.12))
        #expect(shakes(zigzag(400), strokeTime: 0.2))
    }

    @Test func ignoresOrdinaryDragging() {
        #expect(!shakes([CGPoint(x: 0, y: 0), CGPoint(x: 900, y: 400)], strokeTime: 0.5))
        // Past the target and back.
        #expect(!shakes([CGPoint(x: 0, y: 0), CGPoint(x: 900, y: 0), CGPoint(x: 820, y: 0)], strokeTime: 0.2))
        // An unsteady hand.
        #expect(!shakes(zigzag(12), strokeTime: 0.05))
        // Looking around slowly.
        #expect(!shakes(zigzag(300), strokeTime: 0.6))
    }
}
