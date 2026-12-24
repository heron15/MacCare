// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AVFoundation

/// Converts capture audio of any format to 48 kHz floats.
final class AudioConverter {
    private let output: AVAudioFormat
    private var converter: AVAudioConverter?

    init(channels: Int) {
        output = AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: Double(AudioMixer.sampleRate),
            channels: AVAudioChannelCount(channels), interleaved: true
        )!
    }

    func samples(from sampleBuffer: CMSampleBuffer) -> [Float]? {
        guard let description = sampleBuffer.formatDescription, sampleBuffer.numSamples > 0 else { return nil }
        let format = AVAudioFormat(cmAudioFormatDescription: description)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sampleBuffer.numSamples)) else { return nil }
        buffer.frameLength = buffer.frameCapacity
        guard CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer, at: 0, frameCount: Int32(sampleBuffer.numSamples), into: buffer.mutableAudioBufferList
        ) == noErr else { return nil }
        return convert(buffer)
    }

    private func convert(_ buffer: AVAudioPCMBuffer) -> [Float]? {
        // The format changes when the user switches devices while recording.
        if converter?.inputFormat != buffer.format { converter = AVAudioConverter(from: buffer.format, to: output) }
        guard let converter else { return nil }
        let capacity = Double(buffer.frameLength) * output.sampleRate / buffer.format.sampleRate + 64
        guard let result = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: AVAudioFrameCount(capacity)) else { return nil }

        nonisolated(unsafe) var isConsumed = false
        nonisolated(unsafe) let source = buffer
        var error: NSError?
        converter.convert(to: result, error: &error) { _, status in
            if isConsumed {
                status.pointee = .noDataNow
                return nil
            }
            isConsumed = true
            status.pointee = .haveData
            return source
        }
        guard error == nil, let data = result.floatChannelData else { return nil }
        return Array(UnsafeBufferPointer(start: data[0], count: Int(result.frameLength * output.channelCount)))
    }
}
