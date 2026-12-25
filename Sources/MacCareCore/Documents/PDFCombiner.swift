// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

public enum PaperSize: String, Sendable, Codable, CaseIterable, Identifiable {
    case a4, letter, a3

    public var id: Self { self }

    public var title: String {
        switch self {
        case .a4: "A4"
        case .letter: "US Letter"
        case .a3: "A3"
        }
    }

    /// Upright, in points.
    var size: CGSize {
        switch self {
        case .a4: CGSize(width: 595.28, height: 841.89)
        case .letter: CGSize(width: 612, height: 792)
        case .a3: CGSize(width: 841.89, height: 1190.55)
        }
    }
}

public struct PDFCombineOptions: Sendable, Equatable, Codable {
    /// Page size for pictures. Nil makes each page as large as its picture.
    public var paper: PaperSize?
    public var hasMargin = false
    /// Fewer pixels and stronger compression for pictures.
    public var isSmall = false

    public init() {}
}

/// Puts pictures and PDFs into one PDF, in the given order.
public struct PDFCombiner: Sendable {
    private static let margin = 28.0
    private static let smallSide = 1800
    /// Longest side of a page without a paper size, so it opens and prints at a normal size.
    private static let pictureSide = 841.89

    public init() {}

    public func combine(_ files: [URL], password: String, options: PDFCombineOptions) async throws -> Data {
        try await inCancellableBackground {
            let output = PDFDocument()
            for file in files {
                try Task.checkCancellation()
                do {
                    try autoreleasepool {
                        let isPDF = UTType(filenameExtension: file.pathExtension)?.conforms(to: .pdf) == true
                        let source = isPDF ? try PDFReader.openForPages(file, password: password) : try Self.page(from: file, options: options)
                        for index in 0..<source.pageCount {
                            guard let page = source.page(at: index)?.copy() as? PDFPage else { throw TextToolError("Page \(index + 1) could not be read.") }
                            output.insert(page, at: output.pageCount)
                        }
                    }
                } catch let error as TextToolError {
                    throw TextToolError("\(file.lastPathComponent): \(error.localizedDescription)")
                }
            }
            guard output.pageCount > 0, let data = output.dataRepresentation() else { throw TextToolError("The PDF could not be created.") }
            return data
        }
    }

    /// A document with one page that shows the picture.
    private static func page(from file: URL, options: PDFCombineOptions) throws -> PDFDocument {
        let image = try picture(from: file, isSmall: options.isSmall)
        let size = CGSize(width: image.width, height: image.height)
        var page = CGRect(origin: .zero, size: options.paper.map { paper in
            size.width > size.height ? CGSize(width: paper.size.height, height: paper.size.width) : paper.size
        } ?? size.scaled(by: pictureSide / max(size.width, size.height)))
        let margin = options.hasMargin ? margin : 0
        if options.paper == nil { page.size = CGSize(width: page.width + 2 * margin, height: page.height + 2 * margin) }

        let area = page.insetBy(dx: margin, dy: margin)
        let fitted = size.scaled(by: min(area.width / size.width, area.height / size.height))
        let target = CGRect(x: area.midX - fitted.width / 2, y: area.midY - fitted.height / 2, width: fitted.width, height: fitted.height)

        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data), let context = CGContext(consumer: consumer, mediaBox: &page, nil) else {
            throw TextToolError("The PDF could not be created.")
        }
        context.beginPDFPage(nil)
        context.draw(image, in: target)
        context.endPDFPage()
        context.closePDF()
        guard let document = PDFDocument(data: data as Data) else { throw TextToolError("The PDF could not be created.") }
        return document
    }

    /// Photos stay compressed as JPEG inside the PDF. As plain pixels they would be many times larger.
    private static func picture(from file: URL, isSmall: Bool) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0 else { throw TextToolError("This is not a picture macOS can read.") }
        let type = CGImageSourceGetType(source).flatMap { UTType($0 as String) }
        let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let isUpright = (info[kCGImagePropertyOrientation] as? Int ?? 1) == 1

        if !isSmall, type == .jpeg, isUpright, let data = try? Data(contentsOf: file), let image = jpeg(data) { return image }
        let image = try ImageConverter.load(source, maximumSide: isSmall ? smallSide : nil)
        // Screenshots and drawings are sharper, and usually smaller, without JPEG.
        if !isSmall, type == .png || type == .gif { return image }
        let data = try ImageConverter().encode(image, as: .jpeg, quality: isSmall ? 0.65 : 0.9)
        return jpeg(data) ?? image
    }

    private static func jpeg(_ data: Data) -> CGImage? {
        CGDataProvider(data: data as CFData).flatMap { CGImage(jpegDataProviderSource: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent) }
    }
}

private extension CGSize {
    func scaled(by factor: Double) -> CGSize { CGSize(width: width * factor, height: height * factor) }
}
