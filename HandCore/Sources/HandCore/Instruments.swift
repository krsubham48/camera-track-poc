import Foundation
import simd

/// Horizontal strings; a fingertip sounds each one it crosses.
public struct StringSet: Sendable {
    public var minX, maxX: Double
    public var ys: [Double]

    public init(minX: Double, maxX: Double, ys: [Double]) {
        (self.minX, self.maxX, self.ys) = (minX, maxX, ys)
    }

    /// Indices in the order they were crossed.
    public func crossed(from: Point, to: Point) -> [Int] {
        guard from.y != to.y else { return [] }
        let hits = ys.indices.filter { i in
            let y = ys[i]
            guard (from.y - y) * (to.y - y) <= 0, from.y != y else { return false }
            let x = from.x + (to.x - from.x) * (y - from.y) / (to.y - from.y)
            return x >= minX && x <= maxX
        }
        return to.y > from.y ? hits : hits.reversed()
    }
}

public struct Chord: Sendable, Identifiable {
    public var name: String
    /// Low E to high E; nil is a muted string.
    public var frequencies: [Double?]
    public var id: String { name }

    /// `frets` uses the usual chart notation, "x32010".
    init(_ name: String, _ frets: String) {
        let open = [40, 45, 50, 55, 59, 64] // MIDI notes of standard tuning
        self.name = name
        frequencies = zip(open, frets).map { note, fret in
            fret.wholeNumberValue.map { 440 * pow(2, Double(note + $0 - 69) / 12) }
        }
    }

    public static let all = [
        Chord("C", "x32010"), Chord("G", "320003"), Chord("Am", "x02210"),
        Chord("F", "133211"), Chord("Em", "022000"), Chord("D", "xx0232"),
    ]
}

public enum DrumSound: String, CaseIterable, Sendable {
    case kick, snare, hihat, tom, crash
}

public struct DrumPad: Sendable {
    public var sound: DrumSound
    public var center: Point
    public var radius: Double

    public init(sound: DrumSound, center: Point, radius: Double) {
        (self.sound, self.center, self.radius) = (sound, center, radius)
    }

    func contains(_ p: Point) -> Bool {
        // Pads are drawn as flattened ellipses, as seen from the drummer's seat.
        let d = (p - center) / Point(radius, radius * 0.6)
        return simd_length_squared(d) <= 1
    }
}

public struct DrumHit: Sendable {
    public var sound: DrumSound
    public var strength: Double
}

public struct DrumHitDetector: Sendable {
    private var last: [Int: (tip: Point, time: Double)] = [:]
    private var resting: Set<Int> = []
    /// Stage heights per second.
    public var minSpeed: Double
    /// How far ahead to predict, in seconds, to offset camera and processing delay.
    public var lead: Double

    public init(minSpeed: Double = 0.9, lead: Double = 0.04) { (self.minSpeed, self.lead) = (minSpeed, lead) }

    public mutating func update(key: Int, tip: Point, time: Double, pads: [DrumPad]) -> DrumHit? {
        defer { last[key] = (tip, time) }
        guard let previous = last[key], time > previous.time, time - previous.time < 0.25 else {
            resting.remove(key)
            return nil
        }
        let velocity = (tip - previous.tip) / (time - previous.time)
        // Lifting the finger re-arms it.
        if velocity.y < -0.2 { resting.remove(key) }
        guard !resting.contains(key), velocity.y > minSpeed else { return nil }
        let predicted = tip + velocity * lead
        for pad in pads where pad.contains(tip) || pad.contains(predicted) {
            resting.insert(key)
            return DrumHit(sound: pad.sound, strength: min(velocity.y / 4, 1))
        }
        return nil
    }
}

public struct Theremin: Sendable {
    public var width: Double

    public init(width: Double) { self.width = width }

    public func tone(at p: Point) -> (frequency: Double, amplitude: Double) {
        let x = min(max(p.x / width, 0), 1), y = min(max(p.y, 0), 1)
        return (220 * pow(4, x), 0.05 + 0.45 * (1 - y))
    }
}
