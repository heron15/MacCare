// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation
import ImageIO

/// Makes every icon size a Flutter app and a Next.js site need from one square picture.
/// The folders have the same names as in a project, so they can be copied over it.
public enum IconSet {
    struct Icon {
        let path: String
        let side: Int
        /// The App Store refuses icons with transparency.
        var isOpaque = false
    }

    private static let iOSFolder = "Flutter/ios/Runner/Assets.xcassets/AppIcon.appiconset/"

    private static let iOSIcons: [(idiom: String, points: Double, scale: Int)] = [
        ("iphone", 20, 2), ("iphone", 20, 3), ("iphone", 29, 1), ("iphone", 29, 2), ("iphone", 29, 3), ("iphone", 40, 2), ("iphone", 40, 3),
        ("iphone", 60, 2), ("iphone", 60, 3), ("ipad", 20, 1), ("ipad", 20, 2), ("ipad", 29, 1), ("ipad", 29, 2), ("ipad", 40, 1), ("ipad", 40, 2),
        ("ipad", 76, 1), ("ipad", 76, 2), ("ipad", 83.5, 2), ("ios-marketing", 1024, 1),
    ]

    static let icons: [Icon] = {
        var icons: [String: Icon] = [:]
        for icon in iOSIcons {
            let path = iOSFolder + fileName(icon.points, icon.scale)
            icons[path] = Icon(path: path, side: Int(icon.points * Double(icon.scale)), isOpaque: true)
        }
        let others = [("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)]
            .map { Icon(path: "Flutter/android/app/src/main/res/mipmap-\($0.0)/ic_launcher.png", side: $0.1) }
            + [Icon(path: "Flutter/web/favicon.png", side: 16), Icon(path: "Flutter/web/icons/Icon-192.png", side: 192), Icon(path: "Flutter/web/icons/Icon-512.png", side: 512)]
            + [Icon(path: "Next.js/app/icon.png", side: 512), Icon(path: "Next.js/app/apple-icon.png", side: 180, isOpaque: true)]
            + [Icon(path: "Google Play/icon-512.png", side: 512)]
        return icons.values.sorted { $0.path < $1.path } + others
    }()

    /// Returns the new folder. Never replaces an existing one.
    public static func create(from source: URL, in folder: URL) async throws -> URL {
        try await inBackground {
            guard let file = CGImageSourceCreateWithURL(source as CFURL, nil) else { throw TextToolError("This is not a picture macOS can read.") }
            let image = try ImageConverter.load(file, maximumSide: 2048)
            guard image.width == image.height else {
                throw TextToolError("The picture must be square. This one is \(image.width) × \(image.height) pixels.")
            }
            guard image.width >= 512 else { throw TextToolError("The picture must be at least 512 pixels wide. 1024 is best.") }

            let name = source.deletingPathExtension().lastPathComponent + " icons"
            return try NewFile.folder(name, in: folder) { output in
                for icon in icons { try write(png(image, icon), to: output.appending(path: icon.path)) }
                try write(Data(iOSContents().utf8), to: output.appending(path: iOSFolder + "Contents.json"))
                try write(ico(from: image, sides: [16, 32, 48]), to: output.appending(path: "Next.js/app/favicon.ico"))
            }
        }
    }

    private static func png(_ image: CGImage, _ icon: Icon) throws -> Data {
        try autoreleasepool {
            let drawn = try ImageConverter.draw(image, side: icon.side, background: icon.isOpaque ? .white : nil)
            return try ImageConverter(webP: nil).encode(drawn, as: .png, quality: 1)
        }
    }

    private static func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    // MARK: - File formats

    private static func pointText(_ points: Double) -> String { points == points.rounded() ? String(Int(points)) : String(points) }

    /// The names Flutter itself uses.
    private static func fileName(_ points: Double, _ scale: Int) -> String {
        "Icon-App-\(pointText(points))x\(pointText(points))@\(scale)x.png"
    }

    private static func iOSContents() -> String {
        let entries = iOSIcons.map { icon in
            """
                { "filename" : "\(fileName(icon.points, icon.scale))", "idiom" : "\(icon.idiom)", "scale" : "\(icon.scale)x", "size" : "\(pointText(icon.points))x\(pointText(icon.points))" }
            """
        }
        return "{\n  \"images\" : [\n\(entries.joined(separator: ",\n"))\n  ],\n  \"info\" : { \"author\" : \"xcode\", \"version\" : 1 }\n}\n"
    }

    /// An `.ico` file is a short table followed by the pictures, which may be PNG.
    static func ico(from image: CGImage, sides: [Int]) throws -> Data {
        let pictures = try sides.map { try png(image, Icon(path: "", side: $0)) }
        func little<T: FixedWidthInteger>(_ value: T) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
        var table = little(UInt16(0)) + little(UInt16(1)) + little(UInt16(sides.count))
        var offset = 6 + 16 * sides.count
        for (side, picture) in zip(sides, pictures) {
            table += Data([UInt8(side % 256), UInt8(side % 256), 0, 0]) + little(UInt16(1)) + little(UInt16(32))
            table += little(UInt32(picture.count)) + little(UInt32(offset))
            offset += picture.count
        }
        return pictures.reduce(table, +)
    }
}
