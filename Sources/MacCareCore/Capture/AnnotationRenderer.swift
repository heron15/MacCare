// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import CoreImage

/// Draws annotations. The same code draws the live preview and the saved image, so they always match.
public enum AnnotationRenderer {
    /// Expects a context whose origin is at the top left, in points.
    /// `pixelated` is the whole screen image in blocks, shown through pixelate areas.
    public static func draw(_ annotations: [Annotation], in context: CGContext, screen: CGRect, pixelated: CGImage?) {
        // Hidden areas go first, so an arrow over a blurred area stays readable.
        for case let .pixelate(rect) in annotations.map(\.shape) {
            guard let pixelated else { continue }
            context.saveGState()
            context.clip(to: rect)
            drawImage(pixelated, in: screen, context: context)
            context.restoreGState()
        }
        for annotation in annotations {
            context.saveGState()
            draw(annotation, in: context)
            context.restoreGState()
        }
    }

    /// Cuts out `selection` at full resolution and draws the annotations on it.
    public static func export(
        image: CGImage, screen: CGRect, selection: CGRect, annotations: [Annotation], pixelated: CGImage?
    ) -> CGImage? {
        let scale = CGFloat(image.width) / screen.width
        let width = Int((selection.width * scale).rounded()), height = Int((selection.height * scale).rounded())
        guard width > 0, height > 0, let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -selection.minX, y: -selection.minY)
        drawImage(image, in: screen, context: context)
        draw(annotations, in: context, screen: screen, pixelated: pixelated)
        return context.makeImage()
    }

    public static func pixelate(_ image: CGImage, blockSize: CGFloat) -> CGImage? {
        let input = CIImage(cgImage: image)
        let output = input.clampedToExtent()
            .applyingFilter("CIPixellate", parameters: [kCIInputScaleKey: blockSize, kCIInputCenterKey: CIVector(x: 0, y: 0)])
            .cropped(to: input.extent)
        return CIContext().createCGImage(output, from: input.extent)
    }

    /// Core Graphics draws images upside down in a top-left based context, so they are flipped here.
    public static func drawImage(_ image: CGImage, in rect: CGRect, context: CGContext) {
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()
    }

    private static func draw(_ annotation: Annotation, in context: CGContext) {
        let color = NSColor(annotation.color).cgColor
        context.setStrokeColor(color)
        context.setFillColor(color)
        context.setLineWidth(annotation.lineWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        switch annotation.shape {
        case let .pen(points):
            context.addPath(smoothPath(through: points))
            context.strokePath()
        case let .marker(points):
            context.setAlpha(0.4)
            context.setLineWidth(annotation.lineWidth * 4)
            context.addPath(smoothPath(through: points))
            context.strokePath()
        case let .line(start, end):
            context.move(to: start)
            context.addLine(to: end)
            context.strokePath()
        case let .arrow(start, end):
            drawArrow(from: start, to: end, lineWidth: annotation.lineWidth, in: context)
        case let .rectangle(rect):
            context.stroke(rect)
        case let .ellipse(rect):
            context.strokeEllipse(in: rect)
        case let .text(text, point):
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            NSAttributedString(string: text, attributes: textAttributes(color: annotation.color, lineWidth: annotation.lineWidth))
                .draw(at: point)
            NSGraphicsContext.restoreGraphicsState()
        case .pixelate:
            break
        }
    }

    public static func textAttributes(color: ColorValue, lineWidth: CGFloat) -> [NSAttributedString.Key: Any] {
        [
            .font: NSFont.systemFont(ofSize: Annotation.fontSize(forLineWidth: lineWidth), weight: .semibold),
            .foregroundColor: NSColor(color),
        ]
    }

    /// Curves through the midpoints, which removes the corners of a hand-drawn line.
    private static func smoothPath(through points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 2 else {
            path.addLine(to: points.last ?? first)
            return path
        }
        for index in 1..<(points.count - 1) {
            let next = points[index + 1], current = points[index]
            path.addQuadCurve(to: CGPoint(x: (current.x + next.x) / 2, y: (current.y + next.y) / 2), control: current)
        }
        path.addLine(to: points[points.count - 1])
        return path
    }

    private static func drawArrow(from start: CGPoint, to end: CGPoint, lineWidth: CGFloat, in context: CGContext) {
        let length = hypot(end.x - start.x, end.y - start.y)
        guard length > 1 else { return }
        let angle = atan2(end.y - start.y, end.x - start.x)
        let head = min(length, 10 + lineWidth * 3)
        let spread = CGFloat.pi / 7
        // The line stops inside the head, so its round end does not stick out of the tip.
        context.move(to: start)
        context.addLine(to: CGPoint(x: end.x - cos(angle) * head * 0.7, y: end.y - sin(angle) * head * 0.7))
        context.strokePath()
        context.move(to: end)
        context.addLine(to: CGPoint(x: end.x - cos(angle - spread) * head, y: end.y - sin(angle - spread) * head))
        context.addLine(to: CGPoint(x: end.x - cos(angle + spread) * head, y: end.y - sin(angle + spread) * head))
        context.closePath()
        context.fillPath()
    }
}

extension NSColor {
    public convenience init(_ value: ColorValue) {
        self.init(
            srgbRed: CGFloat(value.red) / 255, green: CGFloat(value.green) / 255, blue: CGFloat(value.blue) / 255, alpha: 1
        )
    }
}

extension ColorValue {
    public init?(_ color: NSColor) {
        guard let color = color.usingColorSpace(.sRGB) else { return nil }
        self.init(red: Double(color.redComponent), green: Double(color.greenComponent), blue: Double(color.blueComponent))
    }
}
