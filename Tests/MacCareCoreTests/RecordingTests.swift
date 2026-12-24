// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AVFoundation
import Foundation
import Testing
@testable import MacCareCore

private func seconds(_ value: Double) -> CMTime { CMTime(seconds: value, preferredTimescale: 48_000) }

struct RecordingTimelineTests {
    @Test func leavesOutPauses() {
        var timeline = RecordingTimeline()
        #expect(timeline.position(of: seconds(10)) == nil)
        timeline.begin(at: seconds(10))
        #expect(timeline.position(of: seconds(12)) == seconds(2))
        #expect(timeline.position(of: seconds(9)) == nil)

        timeline.pause(at: seconds(15))
        #expect(timeline.position(of: seconds(16)) == nil)
        #expect(timeline.duration(at: seconds(20)) == seconds(5))
        timeline.resume(at: seconds(25))
        #expect(timeline.position(of: seconds(24)) == nil)
        #expect(timeline.position(of: seconds(26)) == seconds(6))
        #expect(timeline.duration(at: seconds(30)) == seconds(10))
    }
}

struct AudioMixerTests {
    private func stereo(_ value: Float, frames: Int) -> [Float] { Array(repeating: value, count: frames * 2) }

    @Test func addsSourcesAndWaitsForBoth() throws {
        var mixer = AudioMixer(sources: [.system, .microphone])
        mixer.add(stereo(0.25, frames: 100), at: 0, from: .system)
        let early = mixer.takeReady()
        #expect(early == nil)
        mixer.add(stereo(0.5, frames: 60), at: 0, from: .microphone)
        let taken1 = mixer.takeReady()
        let ready = try #require(taken1)
        #expect(ready.frame == 0 && ready.samples == stereo(0.75, frames: 60))
        let taken2 = mixer.finish(at: 120)
        let rest = try #require(taken2)
        #expect(rest.frame == 60 && rest.samples == stereo(0.25, frames: 40) + stereo(0, frames: 20))
    }

    @Test func silentSourceDoesNotBlockForever() throws {
        var mixer = AudioMixer(sources: [.system, .microphone])
        mixer.add(stereo(0.1, frames: 48_000), at: 0, from: .system)
        let taken3 = mixer.takeReady()
        #expect(try #require(taken3).samples.count == 24_000 * 2)
        // Late sound for a part that is already written is dropped, not shifted.
        mixer.add(stereo(0.5, frames: 24_100), at: 0, from: .microphone)
        let taken4 = mixer.takeReady()
        let next = try #require(taken4)
        #expect(next.frame == 24_000 && next.samples.count == 200 && next.samples[0] == 0.6)
    }

    @Test func fillsGapsIgnoresJitterAndLimitsVolume() throws {
        var mixer = AudioMixer(sources: [.system])
        mixer.add(stereo(0.9, frames: 100), at: 0, from: .system)
        mixer.add(stereo(0.9, frames: 100), at: 103, from: .system)
        let taken5 = mixer.takeReady()
        #expect(try #require(taken5).samples == stereo(0.9, frames: 200))
        mixer.add(stereo(2, frames: 10), at: 5200, from: .system)
        let taken6 = mixer.takeReady()
        let later = try #require(taken6)
        #expect(later.samples.count == 5010 * 2 && later.samples.first == 0 && later.samples.last == 1)
    }
}

struct VideoSizeTests {
    @Test func fitsWithEvenNumbersAndNeverEnlarges() {
        #expect(VideoSize.fit(width: 2940, height: 1912, maximumHeight: 1080) == (1660, 1080))
        #expect(VideoSize.fit(width: 301, height: 201, maximumHeight: nil) == (302, 202) || VideoSize.fit(width: 301, height: 201, maximumHeight: nil) == (300, 200))
        #expect(VideoSize.fit(width: 640, height: 480, maximumHeight: 1080) == (640, 480))
    }
}

struct NoiseReducerTests {
    @Test func removesSteadyNoise() throws {
        let reducer = try NoiseReducer()
        var output: [Float] = []
        for _ in 0..<150 { output += reducer.process((0..<960).map { _ in Float.random(in: -0.05...0.05) }) }
        let tail = output.suffix(48_000)
        let level = (tail.reduce(0) { $0 + $1 * $1 } / Float(tail.count)).squareRoot()
        #expect(output.count > 140_000)
        #expect(level < 0.005, "noise was 0.029, now \(level)")
    }
}

struct RecordingWriterTests {
    private let home: TemporaryHome
    init() throws { home = try TemporaryHome() }

    private func frame(_ width: Int, _ height: Int) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
        return try #require(buffer)
    }

    /// Sound of `length` seconds whose first sample was captured at `time`.
    private func tone(at time: Double, length: Double) throws -> CMSampleBuffer {
        let frames = Int(length * 48_000)
        let samples = (0..<frames).flatMap { index -> [Float] in
            let value = sin(Float(index) * 2 * .pi * 440 / 48_000) * 0.3
            return [value, value]
        }
        return try #require(RecordingWriter.sampleBuffer(samples, at: Int64((time * 48_000).rounded())))
    }

    @Test(arguments: VideoCodec.allCases)
    func writesPlayableFileWithoutThePause(codec: VideoCodec) async throws {
        let url = URL(fileURLWithPath: home.path + "/video.mp4")
        let writer = try RecordingWriter(.init(
            url: url, width: 320, height: 240, frameRate: 30, codec: codec, audioSources: [.system, .microphone], reducesNoise: true
        ))
        let picture = try frame(320, 240)
        // Starts at 100 s on the capture clock: 1 s recorded, 2 s paused, 1 s recorded.
        for step in 0..<200 {
            let time = 100 + Double(step) * 0.02
            if step == 50 { writer.pause(at: seconds(101)) }
            if step == 150 { writer.resume(at: seconds(103)) }
            writer.appendVideo(picture, at: seconds(time))
            writer.appendAudio(try tone(at: time, length: 0.02), from: .system)
            writer.appendAudio(try tone(at: time, length: 0.02), from: .microphone)
            try await Task.sleep(for: .milliseconds(1))
        }
        #expect(try await writer.finish(at: seconds(104)))

        let asset = AVURLAsset(url: url)
        #expect(abs(try await asset.load(.duration).seconds - 2) < 0.1)
        let video = try #require(try await asset.loadTracks(withMediaType: .video).first)
        #expect(try await video.load(.naturalSize) == CGSize(width: 320, height: 240))
        let audio = try await asset.loadTracks(withMediaType: .audio)
        #expect(audio.count == 1)
        #expect(abs(try await audio[0].load(.timeRange).duration.seconds - 2) < 0.1)
    }

    @Test func stillScreenKeepsFullLength() async throws {
        let url = URL(fileURLWithPath: home.path + "/still.mp4")
        let writer = try RecordingWriter(.init(
            url: url, width: 320, height: 240, frameRate: 30, codec: .h264, audioSources: [], reducesNoise: false
        ))
        writer.appendVideo(try frame(320, 240), at: seconds(5))
        #expect(try await writer.finish(at: seconds(10)))
        #expect(abs(try await AVURLAsset(url: url).load(.duration).seconds - 5) < 0.1)
    }

    @Test func nothingRecordedIsReported() async throws {
        let writer = try RecordingWriter(.init(
            url: URL(fileURLWithPath: home.path + "/none.mp4"), width: 320, height: 240, frameRate: 30, codec: .h264,
            audioSources: [], reducesNoise: false
        ))
        #expect(try await !writer.finish(at: seconds(1)))
    }
}
