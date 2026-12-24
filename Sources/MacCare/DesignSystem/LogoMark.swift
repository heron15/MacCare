// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics

/// The MacCare logo: a gauge for monitoring around a sparkle for cleaning.
/// The only definition of its shape. Used by the app and by `scripts/make-icon.sh`.
enum LogoMark {
    private static let radius = 0.40
    private static let lineWidth = 0.115
    private static let sparkleRadius = 0.235
    /// The gauge is open at the bottom, like a speedometer.
    private static let startAngle = 135.0
    private static let sweep = 270.0

    /// Outline of the gauge from its start up to `fraction`, in a top-left based square.
    static func gauge(in rect: CGRect, fraction: Double = 1) -> CGPath {
        let arc = CGMutablePath()
        arc.addArc(
            center: CGPoint(x: rect.midX, y: rect.midY), radius: rect.width * radius,
            startAngle: radians(startAngle), endAngle: radians(startAngle + sweep * fraction), clockwise: false
        )
        return arc.copy(strokingWithWidth: rect.width * lineWidth, lineCap: .round, lineJoin: .round, miterLimit: 1)
    }

    /// Four-pointed star with curved sides.
    static func sparkle(in rect: CGRect) -> CGPath {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let length = rect.width * sparkleRadius
        let waist = length * 0.13
        let path = CGMutablePath()
        path.move(to: CGPoint(x: center.x, y: center.y - length))
        for (tip, control) in [
            (CGPoint(x: length, y: 0), CGPoint(x: waist, y: -waist)),
            (CGPoint(x: 0, y: length), CGPoint(x: waist, y: waist)),
            (CGPoint(x: -length, y: 0), CGPoint(x: -waist, y: waist)),
            (CGPoint(x: 0, y: -length), CGPoint(x: -waist, y: -waist)),
        ] {
            path.addQuadCurve(
                to: CGPoint(x: center.x + tip.x, y: center.y + tip.y),
                control: CGPoint(x: center.x + control.x, y: center.y + control.y)
            )
        }
        path.closeSubpath()
        return path
    }

    private static func radians(_ degrees: Double) -> CGFloat { degrees * .pi / 180 }
}
