// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ImageFormat: String, Sendable, CaseIterable, Identifiable, Codable {
    case jpeg, png, webP, heic, avif

    public var id: Self { self }

    public var title: String {
        switch self {
        case .jpeg: "JPEG"
        case .png: "PNG"
        case .webP: "WebP"
        case .heic: "HEIC"
        case .avif: "AVIF"
        }
    }

    public var fileExtension: String { self == .jpeg ? "jpg" : rawValue.lowercased() }
    /// PNG always keeps every detail, so it only gets smaller with fewer pixels.
    public var hasQuality: Bool { self != .png }

    var type: UTType {
        switch self {
        case .jpeg: .jpeg
        case .png: .png
        case .webP: .webP
        case .heic: .heic
        case .avif: UTType("public.avif") ?? .heic
        }
    }

    /// Whether macOS, or the helper for WebP, can write this format.
    public var isAvailable: Bool {
        if self == .webP { return WebPEncoder.bundled != nil }
        let types = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        return types.contains(type.identifier)
    }
}

public struct ImageOptions: Sendable, Equatable, Codable {
    /// Nil keeps the format of each picture.
    public var format: ImageFormat?
    /// 0 to 1.
    public var quality = 0.8
    /// Longest side in pixels. Smaller pictures are not enlarged.
    public var maximumSide: Int?

    public init() {}
}

public struct ImageResult: Sendable, Equatable, Identifiable {
    public let source: URL
    /// Nil when the new file would have been larger, so nothing was written.
    public let output: URL?
    public let oldBytes: Int64
    public let newBytes: Int64

    public var id: URL { source }
}

/// Writes smaller or converted copies next to the originals, which are never changed.
/// The copies have no place, camera or date information.
public struct ImageConverter: Sendable {
    let webP: WebPEncoder?

    public init() { webP = .bundled }
    init(webP: WebPEncoder?) { self.webP = webP }

    public func convert(_ source: URL, options: ImageOptions, folder: URL? = nil) async throws -> ImageResult {
        try await inBackground { try autoreleasepool { try write(source, options: options, folder: folder) } }
    }

    /// The picture as WebP. Fails for animated pictures, which would lose their movement.
    func webPData(from data: Data, quality: Double) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary), CGImageSourceGetCount(source) == 1 else {
            throw TextToolError("This is not a picture macOS can read.")
        }
        return try encode(try Self.load(source, maximumSide: nil), as: .webP, quality: quality)
    }

    private func write(_ source: URL, options: ImageOptions, folder: URL?) throws -> ImageResult {
        guard let file = CGImageSourceCreateWithURL(source as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(file) > 0 else { throw TextToolError("This is not a picture macOS can read.") }
        let original = CGImageSourceGetType(file).flatMap { UTType($0 as String) }
        guard CGImageSourceGetCount(file) == 1 || original?.conforms(to: .heic) == true else {
            throw TextToolError("Animated pictures and pictures with several pages are not supported.")
        }
        let sameFormat = ImageFormat.allCases.first { original == $0.type }
        let format = options.format ?? sameFormat ?? .png

        let image = try Self.load(file, maximumSide: options.maximumSide)
        let data = try encode(image, as: format, quality: options.quality)
        let oldBytes = Int64((try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        if format == sameFormat, Int64(data.count) >= oldBytes {
            return ImageResult(source: source, output: nil, oldBytes: oldBytes, newBytes: Int64(data.count))
        }
        let name = source.deletingPathExtension().lastPathComponent + (format == sameFormat ? "-small" : "")
        let output = try NewFile.write(data, name: name, fileExtension: format.fileExtension, in: folder ?? source.deletingLastPathComponent())
        return ImageResult(source: source, output: output, oldBytes: oldBytes, newBytes: Int64(data.count))
    }

    /// Reads the picture the right way up and no larger than asked, so big photos need little memory.
    static func load(_ source: CGImageSource, maximumSide: Int?) throws -> CGImage {
        let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let side = max(info[kCGImagePropertyPixelWidth] as? Int ?? 0, info[kCGImagePropertyPixelHeight] as? Int ?? 0)
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(side, maximumSide ?? side),
        ] as CFDictionary
        guard side > 0, let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else {
            throw TextToolError("This picture is damaged or not supported.")
        }
        return image
    }

    func encode(_ image: CGImage, as format: ImageFormat, quality: Double) throws -> Data {
        if format == .webP {
            guard let webP else { throw TextToolError("WebP is only available in the finished app.") }
            return try webP.encode(image, quality: quality)
        }
        // JPEG has no transparency. Without a background it would turn black.
        let image = format == .jpeg && image.hasTransparency ? try Self.draw(image, side: nil, background: .white) : image
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, format.type.identifier as CFString, 1, nil) else {
            throw TextToolError("This Mac cannot write \(format.title) files.")
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw TextToolError("The \(format.title) file could not be created.") }
        return data as Data
    }

    /// Redraws a picture, optionally as a square of the given size and on a background.
    static func draw(_ image: CGImage, side: Int?, background: CGColor?) throws -> CGImage {
        let size = CGSize(width: side ?? image.width, height: side ?? image.height)
        let alpha: CGImageAlphaInfo = background == nil ? .premultipliedLast : .noneSkipLast
        guard let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: alpha.rawValue
        ) else { throw TextToolError("There is not enough memory for this picture.") }
        let area = CGRect(origin: .zero, size: size)
        if let background {
            context.setFillColor(background)
            context.fill(area)
        }
        context.interpolationQuality = .high
        context.draw(image, in: area)
        guard let result = context.makeImage() else { throw TextToolError("There is not enough memory for this picture.") }
        return result
    }
}

private extension CGImage {
    var hasTransparency: Bool { ![.none, .noneSkipFirst, .noneSkipLast].contains(alphaInfo) }
}
