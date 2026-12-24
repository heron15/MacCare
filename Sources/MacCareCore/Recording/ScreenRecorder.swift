// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AVFoundation
import ScreenCaptureKit

public struct RecordingRequest: Sendable {
    public var displayID: CGDirectDisplayID
    /// Part of the display in points from its top left. Nil records the whole display.
    public var area: CGRect?
    /// Limits the video height in pixels. Nil keeps the original resolution.
    public var maximumHeight: Int?
    public var frameRate = 30
    public var codec = VideoCodec.h264
    public var includesSystemAudio = true
    public var microphoneID: String?
    public var reducesNoise = true
    public var showsCursor = true
    /// Windows of this app that belong in the video, such as the camera. All its other windows are left out.
    public var ownVisibleWindows: [CGWindowID] = []
    public var outputURL: URL

    public init(displayID: CGDirectDisplayID, outputURL: URL) {
        self.displayID = displayID
        self.outputURL = outputURL
    }
}

public enum VideoSize {
    /// Fits the source into the height limit, keeping its shape. Never enlarges. Encoders need even numbers.
    public static func fit(width: CGFloat, height: CGFloat, maximumHeight: Int?) -> (width: Int, height: Int) {
        let factor = maximumHeight.map { min(1, CGFloat($0) / height) } ?? 1
        func even(_ value: CGFloat) -> Int { max(2, Int((value * factor / 2).rounded()) * 2) }
        return (even(width), even(height))
    }
}

/// Records one display or a part of it to a file.
/// Everything that touches the writer runs on `queue`, which makes sharing this class safe.
public final class ScreenRecorder: NSObject, @unchecked Sendable {
    private let queue = DispatchQueue(label: "maccare.recorder", qos: .userInitiated)
    private let onUnexpectedStop: @Sendable (Error) -> Void
    private var stream: SCStream?
    private var writer: RecordingWriter?
    private var outputURL: URL?

    /// `onUnexpectedStop` is called when macOS ends the recording, for example because a display was unplugged.
    /// Call `stop()` afterwards to keep what was recorded so far.
    public init(onUnexpectedStop: @escaping @Sendable (Error) -> Void) {
        self.onUnexpectedStop = onUnexpectedStop
    }

    public func start(_ request: RecordingRequest) async throws {
        guard ScreenCapturer.hasPermission else { throw CaptureError.noPermission }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == request.displayID }) else {
            throw CaptureError.displayNotFound
        }
        let ownApps = content.applications.filter { $0.processID == getpid() }
        let visible = content.windows.filter { request.ownVisibleWindows.contains($0.windowID) }
        let filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: visible)

        let source = request.area ?? CGRect(origin: .zero, size: filter.contentRect.size)
        let scale = CGFloat(filter.pointPixelScale)
        let size = VideoSize.fit(width: source.width * scale, height: source.height * scale, maximumHeight: request.maximumHeight)

        let configuration = SCStreamConfiguration()
        configuration.sourceRect = source
        configuration.width = size.width
        configuration.height = size.height
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(request.frameRate))
        configuration.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        configuration.colorSpaceName = CGColorSpace.itur_709
        configuration.colorMatrix = CGDisplayStream.yCbCrMatrix_ITU_R_709_2
        configuration.queueDepth = 8
        configuration.showsCursor = request.showsCursor
        configuration.capturesAudio = request.includesSystemAudio
        configuration.sampleRate = AudioMixer.sampleRate
        configuration.channelCount = AudioMixer.channels
        configuration.excludesCurrentProcessAudio = true
        if let microphone = request.microphoneID {
            configuration.captureMicrophone = true
            configuration.microphoneCaptureDeviceID = microphone
        }

        var sources: Set<AudioMixer.Source> = []
        if request.includesSystemAudio { sources.insert(.system) }
        if request.microphoneID != nil { sources.insert(.microphone) }
        let settings = RecordingWriter.Settings(
            url: request.outputURL, width: size.width, height: size.height, frameRate: request.frameRate,
            codec: request.codec, audioSources: sources, reducesNoise: request.reducesNoise
        )
        try queue.sync { writer = try RecordingWriter(settings) }
        outputURL = request.outputURL

        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        if request.includesSystemAudio { try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue) }
        if request.microphoneID != nil { try stream.addStreamOutput(self, type: .microphone, sampleHandlerQueue: queue) }
        self.stream = stream
        do {
            try await stream.startCapture()
        } catch {
            self.stream = nil
            queue.sync { writer = nil }
            throw error
        }
    }

    public func pause() {
        let now = CMClockGetTime(.hostTimeClock)
        queue.async { [self] in writer?.pause(at: now) }
    }

    public func resume() {
        let now = CMClockGetTime(.hostTimeClock)
        queue.async { [self] in writer?.resume(at: now) }
    }

    /// Ends the recording and returns the finished file.
    public func stop() async throws -> URL {
        let end = CMClockGetTime(.hostTimeClock)
        // Fails if macOS already stopped the stream. The file must be completed either way.
        try? await stream?.stopCapture()
        stream = nil
        // After this no more samples can reach the writer.
        nonisolated(unsafe) let finished = queue.sync { () -> RecordingWriter? in
            defer { writer = nil }
            return writer
        }
        guard let finished, let outputURL else { throw CaptureError.failed("There is no recording to save.") }
        guard try await finished.finish(at: end) else { throw CaptureError.failed("The recording was too short.") }
        return outputURL
    }
}

extension ScreenRecorder: SCStreamOutput, SCStreamDelegate {
    public func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard sampleBuffer.isValid, let writer else { return }
        switch type {
        case .screen:
            // Frames without new content carry no picture.
            guard Self.isComplete(sampleBuffer), let frame = sampleBuffer.imageBuffer else { return }
            writer.appendVideo(frame, at: sampleBuffer.presentationTimeStamp)
        case .audio: writer.appendAudio(sampleBuffer, from: .system)
        case .microphone: writer.appendAudio(sampleBuffer, from: .microphone)
        @unknown default: return
        }
        if let error = writer.error {
            self.writer = nil
            onUnexpectedStop(error)
        }
    }

    public func stream(_ stream: SCStream, didStopWithError error: Error) {
        onUnexpectedStop(error)
    }

    private static func isComplete(_ sampleBuffer: CMSampleBuffer) -> Bool {
        let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]]
        return (attachments?.first?[.status] as? Int) == SCFrameStatus.complete.rawValue
    }
}
