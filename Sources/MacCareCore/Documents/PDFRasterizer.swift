// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation
import PDFKit

public struct PDFImageOptions: Sendable, Equatable, Codable {
    public var format = ImageFormat.png
    /// Pixels per inch.
    public var resolution = 150

    public init() {}
}

/// Saves the pages of a PDF as pictures. Works on one page at a time, so long documents need little memory.
public struct PDFRasterizer: Sendable {
    private static let quality = 0.9
    /// About 400 MB of memory while a page is drawn.
    private static let maximumPixels = 100_000_000.0

    private let converter = ImageConverter()

    public init() {}

    public func convert(_ source: URL, pages: String, password: String, options: PDFImageOptions) async throws -> ConversionResult {
        try await inCancellableBackground {
            let document = try PDFReader.open(source, password: password)
            let selected = try PageSelection.parse(pages, pageCount: document.pageCount).flatMap(\.self)
            return try save(document, pages: selected, name: source.deletingPathExtension().lastPathComponent, in: source.deletingLastPathComponent(), options: options)
        }
    }

    /// One page becomes a file, several become a folder.
    func save(_ document: PDFDocument, pages: [Int], name: String, in parent: URL, options: PDFImageOptions) throws -> ConversionResult {
        func write(_ index: Int, name: String, in folder: URL) throws -> URL {
            try Task.checkCancellation()
            return try autoreleasepool {
                guard let page = document.page(at: index) else { throw TextToolError("Page \(index + 1) could not be read.") }
                let data = try converter.encode(Self.draw(page, resolution: options.resolution), as: options.format, quality: Self.quality)
                return try NewFile.write(data, name: name, fileExtension: options.format.fileExtension, in: folder)
            }
        }
        if pages.count == 1 {
            return ConversionResult(output: try write(pages[0], name: name, in: parent), fileCount: 1)
        }
        let digits = String((pages.max() ?? 0) + 1).count
        let folder = try NewFile.folder(name + " images", in: parent) { folder in
            for index in pages {
                let number = String(index + 1)
                _ = try write(index, name: "\(name) \(String(repeating: "0", count: digits - number.count))\(number)", in: folder)
            }
        }
        return ConversionResult(output: folder, fileCount: pages.count)
    }

    static func draw(_ page: PDFPage, resolution: Int) throws -> CGImage {
        // `bounds` ignores the rotation of the page, `draw` does not.
        let box = page.bounds(for: .cropBox)
        let size = page.rotation % 180 == 0 ? box.size : CGSize(width: box.height, height: box.width)
        var scale = Double(resolution) / 72
        let pixels = size.width * size.height * scale * scale
        if pixels > maximumPixels { scale *= (maximumPixels / pixels).squareRoot() }
        let width = max(1, Int((size.width * scale).rounded())), height = max(1, Int((size.height * scale).rounded()))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw TextToolError("There is not enough memory for this page.") }
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .high
        context.scaleBy(x: Double(width) / size.width, y: Double(height) / size.height)
        page.draw(with: .cropBox, to: context)
        guard let image = context.makeImage() else { throw TextToolError("There is not enough memory for this page.") }
        return image
    }
}
