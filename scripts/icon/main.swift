// Draws the app icon at every size macOS needs. Run through scripts/make-icon.sh.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: colorSpace, components: [
        CGFloat(hex >> 16 & 0xFF) / 255, CGFloat(hex >> 8 & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, alpha,
    ])!
}

func drawIcon(pixels: Int) -> CGImage {
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    // Draw on a 1024-point canvas with the origin at the top left.
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: -scale)
    context.translateBy(x: 0, y: -1024)

    // Apple's icon grid: an 824-point rounded square, centred.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 24 * scale, color: color(0x000000, 0.3))
    context.addPath(shape)
    context.setFillColor(color(0x1557D6))
    context.fillPath()
    context.restoreGState()

    context.addPath(shape)
    context.clip()
    let background = CGGradient(
        colorsSpace: colorSpace, colors: [color(0x22C7B8), color(0x1A8FE3), color(0x2347C5)] as CFArray, locations: [0, 0.5, 1]
    )!
    context.drawLinearGradient(background, start: tile.origin, end: CGPoint(x: tile.maxX, y: tile.maxY), options: [])

    let mark = tile.insetBy(dx: 122, dy: 122).offsetBy(dx: 0, dy: 18)
    context.addPath(LogoMark.gauge(in: mark))
    context.setFillColor(color(0xFFFFFF, 0.28))
    context.fillPath()
    context.setFillColor(color(0xFFFFFF))
    context.addPath(LogoMark.gauge(in: mark, fraction: 0.68))
    context.fillPath()
    context.addPath(LogoMark.sparkle(in: mark))
    context.fillPath()
    return context.makeImage()!
}

let output = URL(fileURLWithPath: CommandLine.arguments[1])
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        let destination = CGImageDestinationCreateWithURL(
            output.appendingPathComponent(name) as CFURL, UTType.png.identifier as CFString, 1, nil
        )!
        CGImageDestinationAddImage(destination, drawIcon(pixels: points * scale), nil)
        guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(name)") }
    }
}
