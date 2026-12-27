// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import ImageIO
import MacCareCore
import SwiftUI

/// Small pictures that were already drawn, so scrolling back is instant. Holds at most about 16 MB.
@MainActor
final class ThumbnailCache {
    private final class Entry {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    private let entries = NSCache<NSString, Entry>()

    init() { entries.totalCostLimit = 16_000_000 }

    subscript(key: String) -> CGImage? {
        get { entries.object(forKey: key as NSString)?.image }
        set {
            guard let newValue else { return }
            entries.setObject(Entry(newValue), forKey: key as NSString, cost: newValue.bytesPerRow * newValue.height)
        }
    }

    func removeAll() { entries.removeAllObjects() }
}

/// Draws a file, an SVG or a picture from the internet in a small size.
struct AssetThumbnail: View {
    enum Source: Equatable {
        case file(URL, Date)
        case svg(String)
        case online(URL)

        var key: String {
            switch self {
            case let .file(url, date): "\(url.path)|\(date.timeIntervalSince1970)"
            case let .svg(text): text
            case let .online(url): url.absoluteString
            }
        }
    }

    let source: Source?
    /// Shown while there is no picture.
    let symbol: String
    let size: CGFloat
    @Environment(FlutterCodeStore.self) private var store
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            if let image {
                Image(decorative: image, scale: 2).resizable().scaledToFit().padding(size * 0.06)
            } else {
                Image(systemName: symbol).font(.system(size: size * 0.36)).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        // A middle gray, because icons can be black as well as white.
        .background(Color(white: 0.62).opacity(0.55), in: .rect(cornerRadius: 6))
        .task(id: source) { await load() }
        .accessibilityHidden(true)
    }

    private func load() async {
        guard let source else { return image = nil }
        let key = source.key
        if let known = store.thumbnails[key] { return image = known }
        let pixels = Int(size * 2)
        var data: Data?
        if case let .online(url) = source { data = try? await OnlineAssetClient().preview(url) }
        let new = try? await inBackground { [data] in Self.draw(source, data: data, pixels: pixels) }
        guard !Task.isCancelled else { return }
        image = new ?? nil
        store.thumbnails[key] = image
    }

    nonisolated private static func draw(_ source: Source, data: Data?, pixels: Int) -> CGImage? {
        autoreleasepool {
            switch source {
            case let .svg(text): return drawSVG(Data(text.utf8), pixels: pixels)
            case let .file(url, _):
                if url.pathExtension.lowercased() == "svg" { return (try? Data(contentsOf: url)).flatMap { drawSVG($0, pixels: pixels) } }
                return CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { shrink($0, pixels: pixels) }
            case .online: return data.flatMap { CGImageSourceCreateWithData($0 as CFData, nil) }.flatMap { shrink($0, pixels: pixels) }
            }
        }
    }

    /// Never opens the picture in its full size.
    nonisolated private static func shrink(_ source: CGImageSource, pixels: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
        ] as CFDictionary)
    }

    nonisolated private static func drawSVG(_ data: Data, pixels: Int) -> CGImage? {
        guard let picture = NSImage(data: data), picture.size.width > 0, picture.size.height > 0 else { return nil }
        let scale = CGFloat(pixels) / max(picture.size.width, picture.size.height)
        let (width, height) = (max(1, Int(picture.size.width * scale)), max(1, Int(picture.size.height * scale)))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        picture.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }
}

extension FlutterAsset.Kind {
    var symbol: String {
        switch self {
        case .image: "photo"
        case .vector: "square.on.circle"
        case .animation: "play.circle"
        case .sound: "waveform"
        case .video: "film"
        case .font: "textformat"
        case .other: "doc"
        }
    }

    var title: String {
        switch self {
        case .image: "Pictures"
        case .vector: "Icons (SVG)"
        case .animation: "Animations"
        case .sound: "Sounds"
        case .video: "Videos"
        case .font: "Fonts"
        case .other: "Other"
        }
    }

    var canBeDrawn: Bool { self == .image || self == .vector }
}
