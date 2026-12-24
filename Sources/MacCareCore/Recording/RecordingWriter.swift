// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AVFoundation

public enum VideoCodec: String, Sendable, Codable, CaseIterable {
    case h264, hevc
}

/// Writes screen frames and sound to an MP4 file. All calls must come from one queue.
final class RecordingWriter {
    struct Settings {
        let url: URL
        let width: Int
        let height: Int
        let frameRate: Int
        let codec: VideoCodec
        let audioSources: Set<AudioMixer.Source>
        let reducesNoise: Bool
    }

    private static let microphoneTolerance = Int64(AudioMixer.sampleRate / 10)

    private let settings: Settings
    private let writer: AVAssetWriter
    private let video: AVAssetWriterInput
    private let pixels: AVAssetWriterInputPixelBufferAdaptor
    private let audio: AVAssetWriterInput?

    private var timeline = RecordingTimeline()
    private var mixer: AudioMixer
    private let systemConverter = AudioConverter(channels: AudioMixer.channels)
    private let microphoneConverter = AudioConverter(channels: 1)
    private let noiseReducer: NoiseReducer?
    /// Where the next noise-reduced sample belongs. Nil at the start and after a pause.
    private var microphonePosition: Int64?

    private var lastFrame: CVPixelBuffer?
    private var lastFrameTime = CMTime.invalid
    private var waitingAudio: [CMSampleBuffer] = []

    init(_ settings: Settings) throws {
        self.settings = settings
        writer = try AVAssetWriter(outputURL: settings.url, fileType: .mp4)
        video = AVAssetWriterInput(mediaType: .video, outputSettings: Self.videoSettings(settings))
        video.expectsMediaDataInRealTime = true
        pixels = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video)
        writer.add(video)

        if settings.audioSources.isEmpty {
            audio = nil
        } else {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: AudioMixer.sampleRate,
                AVNumberOfChannelsKey: AudioMixer.channels, AVEncoderBitRateKey: 192_000,
            ])
            input.expectsMediaDataInRealTime = true
            writer.add(input)
            audio = input
        }
        mixer = AudioMixer(sources: settings.audioSources)
        noiseReducer = settings.reducesNoise && settings.audioSources.contains(.microphone) ? try NoiseReducer() : nil
    }

    var error: Error? { writer.status == .failed ? writer.error : nil }

    func pause(at time: CMTime) {
        timeline.pause(at: time)
        microphonePosition = nil
    }

    func resume(at time: CMTime) { timeline.resume(at: time) }

    // MARK: - Video

    func appendVideo(_ frame: CVPixelBuffer, at time: CMTime) {
        guard !timeline.isPaused else { return }
        if !timeline.hasStarted {
            guard writer.startWriting() else { return }
            writer.startSession(atSourceTime: .zero)
            timeline.begin(at: time)
        }
        guard let position = timeline.position(of: time) else { return }
        write(frame, at: position)
    }

    private func write(_ frame: CVPixelBuffer, at position: CMTime) {
        guard !lastFrameTime.isValid || position > lastFrameTime, video.isReadyForMoreMediaData else { return }
        guard pixels.append(frame, withPresentationTime: position) else { return }
        lastFrame = frame
        lastFrameTime = position
    }

    // MARK: - Audio

    func appendAudio(_ sampleBuffer: CMSampleBuffer, from source: AudioMixer.Source) {
        guard audio != nil, let position = timeline.position(of: sampleBuffer.presentationTimeStamp) else { return }
        let frame = Int64((position.seconds * Double(AudioMixer.sampleRate)).rounded())

        switch source {
        case .system:
            guard let samples = systemConverter.samples(from: sampleBuffer) else { return }
            mixer.add(samples, at: frame, from: .system)
        case .microphone:
            guard var mono = microphoneConverter.samples(from: sampleBuffer) else { return }
            var start = frame
            if let noiseReducer {
                // Output is delayed and comes in blocks, so its position is counted from the first packet.
                let expected = frame - noiseReducer.latency - Int64(noiseReducer.waiting.count)
                start = microphonePosition ?? expected
                // Packets went missing, for example while a Bluetooth microphone reconnected.
                if abs(start - expected) > Self.microphoneTolerance { start = expected }
                mono = noiseReducer.process(mono)
                microphonePosition = start + Int64(mono.count)
            }
            guard !mono.isEmpty else { return }
            mixer.add(mono.flatMap { [$0, $0] }, at: start, from: .microphone)
        }
        if let ready = mixer.takeReady() { queueAudio(ready) }
    }

    private func queueAudio(_ chunk: (frame: Int64, samples: [Float])) {
        if let buffer = Self.sampleBuffer(chunk.samples, at: chunk.frame) { waitingAudio.append(buffer) }
        flushAudio()
    }

    /// Sound that the encoder cannot take yet waits instead of being dropped.
    private func flushAudio() {
        guard let audio else { return }
        while let next = waitingAudio.first, audio.isReadyForMoreMediaData {
            guard audio.append(next) else { return }
            waitingAudio.removeFirst()
        }
    }

    // MARK: - Finishing

    /// Completes the file. Returns false if nothing was recorded.
    func finish(at time: CMTime) async throws -> Bool {
        guard timeline.hasStarted else {
            writer.cancelWriting()
            return false
        }
        let end = timeline.duration(at: time)
        // A still screen sends no new frames. Repeating the last one gives the video its full length.
        if let lastFrame, end - lastFrameTime > CMTime(value: 1, timescale: CMTimeScale(settings.frameRate)) {
            for _ in 0..<50 where !video.isReadyForMoreMediaData { try? await Task.sleep(for: .milliseconds(10)) }
            write(lastFrame, at: end - CMTime(value: 1, timescale: CMTimeScale(settings.frameRate)))
        }
        if audio != nil, let rest = mixer.finish(at: Int64(end.seconds * Double(AudioMixer.sampleRate))) { queueAudio(rest) }
        for _ in 0..<200 where !waitingAudio.isEmpty {
            try? await Task.sleep(for: .milliseconds(10))
            flushAudio()
        }
        video.markAsFinished()
        audio?.markAsFinished()
        writer.endSession(atSourceTime: end)
        await writer.finishWriting()
        if writer.status != .completed { throw writer.error ?? CaptureError.failed("The video could not be saved.") }
        return true
    }

    // MARK: - Formats

    private static func videoSettings(_ settings: Settings) -> [String: Any] {
        let pixelsPerSecond = Double(settings.width * settings.height * settings.frameRate)
        let bitsPerPixel = settings.codec == .hevc ? 0.06 : 0.1
        return [
            AVVideoCodecKey: settings.codec == .hevc ? AVVideoCodecType.hevc : AVVideoCodecType.h264,
            AVVideoWidthKey: settings.width,
            AVVideoHeightKey: settings.height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: Int(min(max(pixelsPerSecond * bitsPerPixel, 2_000_000), 60_000_000)),
                AVVideoExpectedSourceFrameRateKey: settings.frameRate,
                AVVideoMaxKeyFrameIntervalDurationKey: 2,
            ],
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
        ]
    }

    static func sampleBuffer(_ samples: [Float], at frame: Int64) -> CMSampleBuffer? {
        let bytesPerFrame = UInt32(AudioMixer.channels * MemoryLayout<Float>.size)
        var format = AudioStreamBasicDescription(
            mSampleRate: Double(AudioMixer.sampleRate), mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, mBytesPerPacket: bytesPerFrame,
            mFramesPerPacket: 1, mBytesPerFrame: bytesPerFrame, mChannelsPerFrame: UInt32(AudioMixer.channels),
            mBitsPerChannel: 32, mReserved: 0
        )
        var description: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(
            allocator: nil, asbd: &format, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil,
            extensions: nil, formatDescriptionOut: &description
        )
        let size = samples.count * MemoryLayout<Float>.size
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(
            allocator: nil, memoryBlock: nil, blockLength: size, blockAllocator: nil, customBlockSource: nil,
            offsetToData: 0, dataLength: size, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block
        )
        guard let description, let block else { return nil }
        CMBlockBufferReplaceDataBytes(with: samples, blockBuffer: block, offsetIntoDestination: 0, dataLength: size)
        var result: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: nil, dataBuffer: block, formatDescription: description, sampleCount: samples.count / AudioMixer.channels,
            presentationTimeStamp: CMTime(value: frame, timescale: CMTimeScale(AudioMixer.sampleRate)),
            packetDescriptions: nil, sampleBufferOut: &result
        )
        return result
    }
}
