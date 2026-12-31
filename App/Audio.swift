@preconcurrency import AVFoundation
import HandCore
import os

private let sampleRate = 44100.0

private struct Voice {
    var frequency = 440.0
    var target = 0.0 // wanted amplitude
    var amplitude = 0.0
    var phase = 0.0
}

/// Built outside the main actor: the render block runs on the audio thread.
private func makeThereminNode(_ voices: OSAllocatedUnfairLock<[Voice]>, format: AVAudioFormat) -> AVAudioSourceNode {
    AVAudioSourceNode(format: format) { _, _, frameCount, bufferList in
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
        guard let out = buffers[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
        voices.withLockUnchecked { voices in
            for n in 0..<Int(frameCount) {
                var sample = 0.0
                for i in voices.indices {
                    voices[i].amplitude += (voices[i].target - voices[i].amplitude) * 0.002
                    voices[i].phase += 2 * .pi * voices[i].frequency / sampleRate
                    if voices[i].phase > 2 * .pi { voices[i].phase -= 2 * .pi }
                    sample += sin(voices[i].phase) * voices[i].amplitude * 0.5
                }
                out[n] = Float(sample)
            }
        }
        return noErr
    }
}

/// Built outside the main actor: the tap runs on an audio thread.
private func record(_ node: AVAudioNode, format: AVAudioFormat, into file: AVAudioFile) {
    node.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
        try? file.write(from: buffer)
    }
}

@MainActor
final class Audio {
    private var recording: AVAudioFile?
    private let engine = AVAudioEngine()
    /// Every sound goes through here and then a limiter, so piled-up notes don't distort.
    private let mix = AVAudioMixerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
    private var players: [AVAudioPlayerNode] = []
    private var next = 0
    private var cache: [String: AVAudioPCMBuffer] = [:]
    private let voices = OSAllocatedUnfairLock(initialState: [Voice(), Voice()])

    init() {
        let limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
            componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter,
            componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
        engine.attach(mix)
        engine.attach(limiter)
        engine.connect(mix, to: limiter, format: format)
        engine.connect(limiter, to: engine.mainMixerNode, format: format)
        for _ in 0..<16 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: mix, format: format)
            players.append(player)
        }
        let theremin = makeThereminNode(voices, format: format)
        engine.attach(theremin)
        engine.connect(theremin, to: mix, format: format)
        try? engine.start()
    }

    func pluck(_ frequency: Double) {
        play("string \(frequency)", volume: 0.22) { Synth.pluck(frequency: frequency, sampleRate: sampleRate, duration: 2) }
    }

    func drum(_ sound: DrumSound, strength: Double) {
        play(sound.rawValue, volume: Float(0.3 + 0.4 * strength)) { Synth.drum(sound, sampleRate: sampleRate) }
    }

    func key(_ frequency: Double) {
        play("key \(frequency)", volume: 0.45) { Synth.key(frequency: frequency, sampleRate: sampleRate) }
    }

    /// Captures everything the app plays into an AAC file.
    func startRecording(to url: URL) throws {
        stopRecording()
        if !engine.isRunning { try engine.start() }
        let format = engine.mainMixerNode.outputFormat(forBus: 0)
        let file = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
        ])
        recording = file
        record(engine.mainMixerNode, format: format, into: file)
    }

    /// Returns the finished file, if one was being written.
    @discardableResult
    func stopRecording() -> URL? {
        guard let file = recording else { return nil }
        engine.mainMixerNode.removeTap(onBus: 0)
        file.close()
        recording = nil
        return file.url
    }

    /// Up to two sustained tones; missing ones fade out.
    func sustain(_ tones: [(frequency: Double, amplitude: Double)]) {
        voices.withLock { voices in
            for i in voices.indices {
                if i < tones.count {
                    voices[i].frequency = tones[i].frequency
                    voices[i].target = tones[i].amplitude
                } else {
                    voices[i].target = 0
                }
            }
        }
    }

    private func play(_ key: String, volume: Float, render: () -> [Float]) {
        if !engine.isRunning { try? engine.start() }
        guard engine.isRunning else { return }
        let buffer = cache[key] ?? {
            let samples = render()
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
            buffer.frameLength = buffer.frameCapacity
            buffer.floatChannelData![0].update(from: samples, count: samples.count)
            cache[key] = buffer
            return buffer
        }()
        let player = players[next]
        next = (next + 1) % players.count
        player.volume = volume
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        player.play()
    }
}
