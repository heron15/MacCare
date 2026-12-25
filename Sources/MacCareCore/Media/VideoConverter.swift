// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

public struct VideoOptions: Codable, Sendable, Equatable {
    /// The longest size the picture may have. A smaller video is never made larger.
    public enum Size: String, Codable, Sendable, CaseIterable, Identifiable {
        case p2160, p1080, p720, p540, p480

        public var id: Self { self }

        public var title: String {
            switch self {
            case .p2160: "4K (2160p)"
            case .p1080: "Full HD (1080p)"
            case .p720: "HD (720p)"
            case .p540: "540p"
            case .p480: "480p"
            }
        }

        /// The two large sizes use HEVC, which needs about half the space of H.264 and plays on every device since 2017.
        var preset: String {
            switch self {
            case .p2160: AVAssetExportPresetHEVC3840x2160
            case .p1080: AVAssetExportPresetHEVC1920x1080
            case .p720: AVAssetExportPreset1280x720
            case .p540: AVAssetExportPreset960x540
            case .p480: AVAssetExportPreset640x480
            }
        }

        var label: String { String(rawValue.dropFirst()) + "p" }
    }

    public var size = Size.p1080
    public var removesSound = false

    public init() {}
}

public struct GIFOptions: Codable, Sendable, Equatable {
    public var width = 640
    public var framesPerSecond = 12

    public init() {}
}

/// Makes videos smaller, cuts them, and turns them into GIFs or sound files, with what macOS brings along.
/// The original is never changed. The result is saved next to it.
public struct VideoConverter: Sendable {
    /// A GIF keeps every picture in memory until it is written, so it has to stay short.
    public static let longestGIF: Double = 30

    public init() {}

    // MARK: - Smaller

    public func compress(_ file: URL, options: VideoOptions) async throws -> ConversionResult {
        let asset = try await Self.playable(file)
        let source: AVAsset = options.removesSound ? try await Self.withoutSound(asset) : asset
        let output = try await export(source, preset: options.size.preset, type: .mp4, range: nil, original: file, name: " (\(options.size.label))", fileExtension: "mp4")
        return ConversionResult(output: output, fileCount: 1, note: Self.sizeNote(from: file, to: output))
    }

    /// Cuts without encoding again, so it is fast and loses no quality. The cut lands on the nearest full picture before `start`.
    public func trim(_ file: URL, from start: String, to end: String) async throws -> ConversionResult {
        let asset = try await Self.playable(file)
        guard let range = try await Self.range(of: asset, from: start, to: end) else { throw TextToolError("Enter where the part starts or where it ends, such as 0:05 and 1:20.") }
        let isMovie = file.pathExtension.lowercased() == "mov"
        let output = try await export(
            asset, preset: AVAssetExportPresetPassthrough, type: isMovie ? .mov : .mp4, range: range, original: file, name: " (cut)", fileExtension: isMovie ? "mov" : "mp4"
        )
        return ConversionResult(output: output, fileCount: 1)
    }

    public func extractSound(_ file: URL) async throws -> ConversionResult {
        let asset = AVURLAsset(url: file)
        guard (try? await asset.loadTracks(withMediaType: .audio).isEmpty) == false else { throw TextToolError("This video has no sound.") }
        let output = try await export(asset, preset: AVAssetExportPresetAppleM4A, type: .m4a, range: nil, original: file, name: "", fileExtension: "m4a")
        return ConversionResult(output: output, fileCount: 1)
    }

    private func export(
        _ asset: AVAsset, preset: String, type: AVFileType, range: CMTimeRange?, original: URL, name: String, fileExtension: String
    ) async throws -> URL {
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else { throw TextToolError("This video cannot be converted on this Mac.") }
        guard session.supportedFileTypes.contains(type) else { throw TextToolError("This kind of video cannot be saved as .\(fileExtension).") }
        if let range { session.timeRange = range }
        session.shouldOptimizeForNetworkUse = true
        return try await Self.saveNextTo(original, name: name, fileExtension: fileExtension) { temporary in
            do {
                try await session.export(to: temporary, as: type)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw TextToolError("The video could not be converted. \(error.localizedDescription)")
            }
        }
    }

    // MARK: - GIF

    /// `start` and `end` are times such as `0:05`. Empty means from the beginning and to the end.
    public func makeGIF(_ file: URL, options: GIFOptions, from start: String, to end: String) async throws -> ConversionResult {
        let asset = try await Self.playable(file)
        let duration = try await asset.load(.duration).seconds
        let range = try await Self.range(of: asset, from: start, to: end) ?? CMTimeRange(start: .zero, duration: CMTime(seconds: duration, preferredTimescale: 600))
        guard range.duration.seconds <= Self.longestGIF else {
            throw TextToolError("A GIF can be \(Int(Self.longestGIF)) seconds long at most. Choose a shorter part with From and To.")
        }
        let rate = min(max(options.framesPerSecond, 1), 30)
        let count = max(Int(range.duration.seconds * Double(rate)), 1)
        let times = (0..<count).map { CMTime(seconds: range.start.seconds + Double($0) / Double(rate), preferredTimescale: 600) }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        // Only the width is limited. A smaller video is not made larger.
        generator.maximumSize = CGSize(width: min(max(options.width, 100), 1600), height: 10_000)
        let tolerance = CMTime(value: 1, timescale: CMTimeScale(rate * 2))
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        let output = try await Self.saveNextTo(file, name: "", fileExtension: "gif") { temporary in
            guard let destination = CGImageDestinationCreateWithURL(temporary as CFURL, UTType.gif.identifier as CFString, count, nil) else {
                throw TextToolError("The GIF could not be created.")
            }
            CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
            let frame = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFUnclampedDelayTime: 1 / Double(rate)]] as CFDictionary
            var added = 0
            for await result in generator.images(for: times) {
                try Task.checkCancellation()
                // A picture that cannot be read, usually the very last one, is left out.
                guard let image = try? result.image else { continue }
                CGImageDestinationAddImage(destination, image, frame)
                added += 1
            }
            guard added > 0, CGImageDestinationFinalize(destination) else { throw TextToolError("No pictures could be read from this video.") }
        }
        return ConversionResult(output: output, fileCount: 1, note: Self.sizeNote(from: file, to: output))
    }

    // MARK: - Shared

    private static func playable(_ file: URL) async throws -> AVURLAsset {
        let asset = AVURLAsset(url: file)
        guard (try? await asset.loadTracks(withMediaType: .video).isEmpty) == false else { throw TextToolError("This is not a video, or macOS cannot read it.") }
        return asset
    }

    /// The same video with its sound track left out.
    private static func withoutSound(_ asset: AVAsset) async throws -> AVAsset {
        let composition = AVMutableComposition()
        let duration = try await asset.load(.duration)
        for track in try await asset.loadTracks(withMediaType: .video) {
            guard let copy = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { continue }
            try copy.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: track, at: .zero)
            copy.preferredTransform = try await track.load(.preferredTransform)
        }
        return composition
    }

    /// Nil when both times are empty.
    private static func range(of asset: AVAsset, from start: String, to end: String) async throws -> CMTimeRange? {
        let (from, to) = (try seconds(start), try seconds(end))
        guard from != nil || to != nil else { return nil }
        let duration = try await asset.load(.duration).seconds
        let first = from ?? 0
        let last = min(to ?? duration, duration)
        guard first < last else { throw TextToolError("The part must end after it starts, and start before the video ends (\(clock(duration))).") }
        return CMTimeRange(start: CMTime(seconds: first, preferredTimescale: 600), end: CMTime(seconds: last, preferredTimescale: 600))
    }

    /// Reads `75`, `1:15`, `1:15.5` and `1:02:03`. Empty text is nil.
    static func seconds(_ text: String) throws -> Double? {
        let text = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !text.isEmpty else { return nil }
        let parts = text.split(separator: ":", omittingEmptySubsequences: false).map { Double($0) }
        guard (1...3).contains(parts.count), parts.allSatisfy({ $0.map { $0 >= 0 && $0.isFinite } ?? false }) else {
            throw TextToolError("Write times like 0:05, 1:20 or 75.")
        }
        return parts.compactMap(\.self).reduce(0) { $0 * 60 + $1 }
    }

    private static func clock(_ seconds: Double) -> String {
        Duration.seconds(Int(seconds)).formatted(.time(pattern: seconds < 3600 ? .minuteSecond : .hourMinuteSecond))
    }

    private static func sizeNote(from original: URL, to output: URL) -> String? {
        func size(_ url: URL) -> Int64? { (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) }
        guard let old = size(original), let new = size(output) else { return nil }
        return "\(old.formatted(.byteCount(style: .file))) → \(new.formatted(.byteCount(style: .file)))"
    }

    /// Writes into a temporary file first. It only gets its place next to the original when it is complete,
    /// and is removed when the work fails or is stopped.
    private static func saveNextTo(_ original: URL, name: String, fileExtension: String, write: (URL) async throws -> Void) async throws -> URL {
        let temporary = FileManager.default.temporaryDirectory.appending(path: "MacCare-\(UUID().uuidString).\(fileExtension)")
        defer { try? FileManager.default.removeItem(at: temporary) }
        try await write(temporary)
        try Task.checkCancellation()
        return try NewFile.move(temporary, name: original.deletingPathExtension().lastPathComponent + name, fileExtension: fileExtension, in: original.deletingLastPathComponent())
    }
}
