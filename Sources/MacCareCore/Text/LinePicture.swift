// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation

/// One line of text cut out of a screenshot: always dark on white and of the same height,
/// whatever the colors and size on screen. The Bangla reader is most accurate that way.
struct LinePicture {
    private(set) var pixels: [UInt8]
    private let width: Int
    private let height: Int
    /// Position and size of the cut in the screenshot, to translate word positions back.
    private let left: CGFloat
    private let scale: CGFloat

    private static let height: CGFloat = 40
    /// White space around the text. Lines that touch the edge are often not read at all.
    private static let border = 12
    private static let maxWidth: CGFloat = 16000

    init?(_ image: CGImage, box: CGRect) {
        // More would show parts of the lines above and below.
        let margin = box.height * 0.1
        let area = box.insetBy(dx: -margin, dy: -margin).integral
            .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard area.width >= 4, area.height >= 4, let part = image.cropping(to: area) else { return nil }

        left = area.minX
        scale = min(Self.height / area.height, Self.maxWidth / area.width)
        width = max(1, Int(area.width * scale))
        height = max(1, Int(area.height * scale))
        pixels = [UInt8](repeating: 255, count: width * height)
        let (width, height) = (width, height)
        let isDrawn = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .high
            context.draw(part, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard isDrawn else { return nil }
        makeDarkOnWhite()
    }

    /// The most common shade is the background, the shade farthest from it is the text.
    private mutating func makeDarkOnWhite() {
        var counts = [Int](repeating: 0, count: 256)
        for pixel in pixels { counts[Int(pixel)] += 1 }
        guard let background = counts.indices.max(by: { counts[$0] < counts[$1] }),
              let darkest = counts.firstIndex(where: { $0 > 0 }), let lightest = counts.lastIndex(where: { $0 > 0 }) else { return }
        let text = background - darkest >= lightest - background ? darkest : lightest
        guard text != background else { return }
        let shades = (0...255).map { shade in
            UInt8(min(255, max(0, 255 * (shade - text) / (background - text))))
        }
        for index in pixels.indices { pixels[index] = shades[Int(pixels[index])] }
    }

    /// Binary PGM, the simplest picture format there is.
    var pgm: Data {
        let fullWidth = width + 2 * Self.border
        let side = Data(repeating: 255, count: Self.border), edge = Data(repeating: 255, count: Self.border * fullWidth)
        var data = Data("P5 \(fullWidth) \(height + 2 * Self.border) 255\n".utf8)
        data += edge
        for row in 0..<height { data += side + pixels[row * width..<(row + 1) * width] + side }
        return data + edge
    }

    func positionInScreenshot(_ x: Int) -> CGFloat { left + CGFloat(x - Self.border) / scale }
}
