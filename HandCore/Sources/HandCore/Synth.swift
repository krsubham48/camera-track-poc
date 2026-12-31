import Foundation

/// Sounds rendered from maths, so the app ships no audio files.
public enum Synth {
    /// Karplus-Strong plucked string.
    public static func pluck(frequency: Double, sampleRate: Double, duration: Double) -> [Float] {
        let period = max(Int(sampleRate / frequency), 2)
        var generator = Noise(seed: UInt64(frequency * 100))
        var ring = (0..<period).map { _ in generator.next() * 0.8 }
        var out = [Float](repeating: 0, count: Int(sampleRate * duration))
        var i = 0
        for n in out.indices {
            let next = (i + 1) % period
            out[n] = ring[i]
            ring[i] = (ring[i] + ring[next]) * 0.497
            i = next
        }
        return out
    }

    public static func drum(_ sound: DrumSound, sampleRate: Double) -> [Float] {
        let duration: Double = switch sound {
        case .kick: 0.35
        case .snare: 0.25
        case .hihat: 0.08
        case .tom: 0.35
        case .crash: 1.2
        }
        var noise = Noise(seed: 7)
        var phase = 0.0
        var previous: Float = 0
        return (0..<Int(sampleRate * duration)).map { n in
            let t = Double(n) / sampleRate
            let white = noise.next()
            let high = (white - previous) / 2 // crude high-pass for cymbals
            previous = white
            let envelope = Float(exp(-t / (duration / 5)))
            func tone(_ hz: Double) -> Float {
                phase += 2 * .pi * hz / sampleRate
                return Float(sin(phase))
            }
            let s: Float = switch sound {
            case .kick: tone(50 + 110 * exp(-t * 30)) * 0.95
            case .snare: tone(185) * 0.35 + white * 0.6
            case .hihat: high * 0.7
            case .tom: tone(100 + 60 * exp(-t * 12)) * 0.8
            case .crash: high * 0.55 + white * 0.2
            }
            return max(-1, min(1, s * envelope))
        }
    }

    private struct Noise {
        var state: UInt64
        init(seed: UInt64) { state = seed | 1 }
        /// -1...1, deterministic (xorshift).
        mutating func next() -> Float {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return Float(state % 20001) / 10000 - 1
        }
    }
}
