// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AVFoundation
import Foundation
import ImageIO
import Testing
@testable import MacCareCore

/// Works on a small video that is made here, in a temporary folder.
/// One test at a time, because one of them looks for half-written files of the others.
@Suite(.serialized) struct VideoTests {
    private let home: TemporaryHome
    private let video: URL

    init() async throws {
        home = try TemporaryHome()
        video = URL(fileURLWithPath: home.path + "/clip.mp4")
        try await Self.makeVideo(at: video, seconds: 3)
    }

    /// Plain pictures that change every frame, ten per second, without sound.
    private static func makeVideo(at url: URL, seconds: Int) async throws {
        let (width, height, frames) = (320, 240, seconds * 10)
        nonisolated(unsafe) let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        nonisolated(unsafe) let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height])
        nonisolated(unsafe) let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
        ])
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        // The writer asks for pictures on its own queue, and no thread that the tests share has to wait for it.
        nonisolated(unsafe) var frame = 0
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
          input.requestMediaDataWhenReady(on: DispatchQueue(label: "maccare.tests.video")) {
            while input.isReadyForMoreMediaData {
                guard frame < frames, writer.status == .writing else {
                    input.markAsFinished()
                    writer.finishWriting { done.resume() }
                    return
                }
                var buffer: CVPixelBuffer?
                CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &buffer)
                if let buffer {
                    CVPixelBufferLockBaseAddress(buffer, [])
                    memset(CVPixelBufferGetBaseAddress(buffer), Int32(frame * 8 % 255), CVPixelBufferGetDataSize(buffer))
                    CVPixelBufferUnlockBaseAddress(buffer, [])
                    adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10))
                }
                frame += 1
            }
          }
        }
        #expect(writer.status == .completed)
    }

    private func duration(of file: URL) async throws -> Double { try await AVURLAsset(url: file).load(.duration).seconds }

    /// Half-written files must never stay behind.
    private func leftovers() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)) ?? []).filter { $0.hasPrefix("MacCare-") }
    }

    @Test func makesAVideoSmallerNextToTheOriginal() async throws {
        var options = VideoOptions()
        options.size = .p720
        let result = try await VideoConverter().compress(video, options: options)
        #expect(result.output.lastPathComponent == "clip (720p).mp4")
        #expect(abs(try await duration(of: result.output) - 3) < 0.3)
        #expect(try await AVURLAsset(url: result.output).loadTracks(withMediaType: .video).count == 1)
        #expect(result.note?.contains("→") == true)
        #expect(FileManager.default.fileExists(atPath: video.path))
        // A second run does not overwrite the first result.
        #expect(try await VideoConverter().compress(video, options: options).output.lastPathComponent != "clip (720p).mp4")
    }

    @Test func cutsAPart() async throws {
        let result = try await VideoConverter().trim(video, from: "0:01", to: "2")
        #expect(result.output.lastPathComponent == "clip (cut).mp4")
        let length = try await duration(of: result.output)
        #expect(length > 0.5 && length < 2.1)
        await #expect(throws: (any Error).self) { try await VideoConverter().trim(video, from: "", to: "") }
        await #expect(throws: (any Error).self) { try await VideoConverter().trim(video, from: "2", to: "1") }
        await #expect(throws: (any Error).self) { try await VideoConverter().trim(video, from: "0:10", to: "") }
        await #expect(throws: (any Error).self) { try await VideoConverter().trim(video, from: "soon", to: "") }
    }

    @Test func makesAGIF() async throws {
        var options = GIFOptions()
        options.width = 160
        options.framesPerSecond = 8
        let result = try await VideoConverter().makeGIF(video, options: options, from: "1", to: "3")
        #expect(result.output.lastPathComponent == "clip.gif")
        let source = try #require(CGImageSourceCreateWithURL(result.output as CFURL, nil))
        #expect((14...16).contains(CGImageSourceGetCount(source)))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(image.width == 160)
    }

    @Test func refusesAGIFThatWouldBeTooLong() async throws {
        let long = URL(fileURLWithPath: home.path + "/long.mp4")
        try await Self.makeVideo(at: long, seconds: 32)
        await #expect(throws: (any Error).self) { try await VideoConverter().makeGIF(long, options: GIFOptions(), from: "", to: "") }
        #expect(try await VideoConverter().makeGIF(long, options: GIFOptions(), from: "30", to: "").output.pathExtension == "gif")
    }

    @Test func saysWhenThereIsNothingToConvert() async throws {
        await #expect(throws: (any Error).self) { try await VideoConverter().extractSound(video) }
        let text = URL(fileURLWithPath: try home.file("notes.mp4", bytes: 500))
        await #expect(throws: (any Error).self) { try await VideoConverter().compress(text, options: VideoOptions()) }
        await #expect(throws: (any Error).self) { try await VideoConverter().makeGIF(text, options: GIFOptions(), from: "", to: "") }
        #expect(try FileManager.default.contentsOfDirectory(atPath: home.path).sorted() == ["clip.mp4", "notes.mp4"])
    }

    @Test func leavesNoTemporaryFiles() async throws {
        _ = try await VideoConverter().makeGIF(video, options: GIFOptions(), from: "", to: "1")
        let video = video
        let working = Task { try await VideoConverter().compress(video, options: VideoOptions()) }
        working.cancel()
        _ = try? await working.value
        #expect(leftovers().isEmpty)
    }

    /// Needs a video with sound, which is made with ffmpeg where that is installed.
    @Test(.enabled(if: InstalledTool.path(of: "ffmpeg") != nil)) func savesTheSound() async throws {
        let ffmpeg = try #require(InstalledTool.path(of: "ffmpeg"))
        let file = home.path + "/talk.mp4"
        _ = try CommandRunner.run(ffmpeg, [
            "-loglevel", "error", "-f", "lavfi", "-i", "testsrc=duration=2:size=320x240:rate=10", "-f", "lavfi", "-i", "sine=frequency=440:duration=2",
            "-c:v", "h264_videotoolbox", "-c:a", "aac", "-shortest", file,
        ])
        let result = try await VideoConverter().extractSound(URL(fileURLWithPath: file))
        #expect(result.output.lastPathComponent == "talk.m4a")
        let asset = AVURLAsset(url: result.output)
        #expect(try await asset.loadTracks(withMediaType: .audio).count == 1)
        #expect(try await asset.loadTracks(withMediaType: .video).isEmpty)
        var options = VideoOptions()
        options.removesSound = true
        let silent = try await VideoConverter().compress(URL(fileURLWithPath: file), options: options)
        #expect(try await AVURLAsset(url: silent.output).loadTracks(withMediaType: .audio).isEmpty)
    }

    @Test func readsTimes() throws {
        #expect(try VideoConverter.seconds("75") == 75)
        #expect(try VideoConverter.seconds(" 1:15 ") == 75)
        #expect(try VideoConverter.seconds("1:02:03") == 3723)
        #expect(try VideoConverter.seconds("0:01,5") == 1.5)
        #expect(try VideoConverter.seconds("") == nil)
        #expect(throws: (any Error).self) { try VideoConverter.seconds("1:2:3:4") }
        #expect(throws: (any Error).self) { try VideoConverter.seconds("-5") }
        #expect(throws: (any Error).self) { try VideoConverter.seconds("1::2") }
    }
}
