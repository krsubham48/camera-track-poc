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

@MainActor
final class Audio {
    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
    private var players: [AVAudioPlayerNode] = []
    private var next = 0
    private var cache: [String: AVAudioPCMBuffer] = [:]
    private let voices = OSAllocatedUnfairLock(initialState: [Voice(), Voice()])

    init() {
        for _ in 0..<16 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            players.append(player)
        }
        let theremin = makeThereminNode(voices, format: format)
        engine.attach(theremin)
        engine.connect(theremin, to: engine.mainMixerNode, format: format)
        try? engine.start()
    }

    func pluck(_ frequency: Double) {
        play("string \(frequency)", volume: 0.5) { Synth.pluck(frequency: frequency, sampleRate: sampleRate, duration: 2) }
    }

    func drum(_ sound: DrumSound, strength: Double) {
        play(sound.rawValue, volume: Float(0.35 + 0.65 * strength)) { Synth.drum(sound, sampleRate: sampleRate) }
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
