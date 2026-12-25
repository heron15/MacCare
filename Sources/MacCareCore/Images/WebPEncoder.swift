// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Accelerate
import CoreGraphics
import Foundation

/// Writes WebP with a small helper program, because macOS can only read this format.
struct WebPEncoder: Sendable {
    let program: URL

    /// The helper inside the finished app. Nil with `swift run`.
    static let bundled: WebPEncoder? = {
        let url = Bundle.main.bundleURL.appending(path: "Contents/Helpers/WebPWriter")
        return FileManager.default.isExecutableFile(atPath: url.path) ? WebPEncoder(program: url) : nil
    }()

    /// `quality` is 0 to 1.
    func encode(_ image: CGImage, quality: Double) throws -> Data {
        guard max(image.width, image.height) <= 16_383 else { throw TextToolError("WebP pictures can be at most 16383 pixels wide or high.") }
        var arguments = [String(image.width), String(image.height)]
        arguments.append(String(Int((min(max(quality, 0), 1) * 100).rounded())))
        return try CommandRunner.data(program.path, arguments, input: try pixels(of: image), timeout: 120)
    }

    /// Red, green, blue and transparency of each pixel, one byte each.
    private func pixels(of image: CGImage) throws -> Data {
        let (width, height, bytesPerRow) = (image.width, image.height, image.width * 4)
        var data = Data(count: bytesPerRow * height)
        let isDrawn = data.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            // Drawing darkens see-through pixels. WebP needs their plain color.
            var buffer = vImage_Buffer(data: bytes.baseAddress, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: bytesPerRow)
            return vImageUnpremultiplyData_RGBA8888(&buffer, &buffer, vImage_Flags(kvImageNoFlags)) == kvImageNoError
        }
        guard isDrawn else { throw TextToolError("There is not enough memory for this picture.") }
        return data
    }
}
