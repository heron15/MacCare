// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AVFoundation
import AudioToolbox

/// Removes background noise from speech with Apple's voice isolation, which runs on this Mac.
final class NoiseReducer {
    private static let blockSize: AVAudioFrameCount = 1024

    let format = AVAudioFormat(standardFormatWithSampleRate: Double(AudioMixer.sampleRate), channels: 1)!
    /// Frames by which the output is late.
    private(set) var latency: Int64 = 0

    private let engine = AVAudioEngine()
    private let input: AVAudioPCMBuffer
    private let output: AVAudioPCMBuffer
    /// Samples received but not processed yet, as work happens in fixed blocks.
    private(set) var waiting: [Float] = []

    init() throws {
        let effect = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
            componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_AUSoundIsolation,
            componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0
        ))
        input = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096)!
        output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096)!

        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        engine.attach(effect)
        let input = input
        engine.inputNode.setManualRenderingInputPCMFormat(format) { _ in input.audioBufferList }
        engine.connect(engine.inputNode, to: effect, format: format)
        engine.connect(effect, to: engine.mainMixerNode, format: format)
        try engine.start()
        latency = Int64(effect.auAudioUnit.latency * format.sampleRate)
    }

    /// Takes mono samples and returns as many clean samples as are ready.
    func process(_ samples: [Float]) -> [Float] {
        waiting += samples
        var result: [Float] = []
        let block = Int(Self.blockSize)
        while waiting.count >= block {
            input.frameLength = Self.blockSize
            waiting.withUnsafeBufferPointer { input.floatChannelData![0].update(from: $0.baseAddress!, count: block) }
            guard (try? engine.renderOffline(Self.blockSize, to: output)) == .success else {
                // Keep the original sound rather than losing it.
                result += waiting.prefix(block)
                waiting.removeFirst(block)
                continue
            }
            result += UnsafeBufferPointer(start: output.floatChannelData![0], count: Int(output.frameLength))
            waiting.removeFirst(block)
        }
        return result
    }
}
