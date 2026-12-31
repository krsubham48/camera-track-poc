import Foundation

public struct PianoKey: Sendable, Equatable {
    public var name: String
    public var frequency: Double
    public var isBlack: Bool
    /// Horizontal extent in stage units.
    public var minX, maxX: Double
}

/// Ten white keys from C4 to E5, with their black keys, drawn between `top` and `bottom`.
public struct PianoKeyboard: Sendable {
    public var minX, maxX, top, bottom: Double
    public let keys: [PianoKey]

    public init(minX: Double, maxX: Double, top: Double, bottom: Double) {
        (self.minX, self.maxX, self.top, self.bottom) = (minX, maxX, top, bottom)
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let width = (maxX - minX) / 10
        var keys: [PianoKey] = []
        var white = 0
        for midi in 60...76 {
            let name = names[midi % 12]
            let isBlack = name.hasSuffix("#")
            let left = minX + Double(white) * width
            let frequency = 440 * pow(2, Double(midi - 69) / 12)
            keys.append(PianoKey(name: "\(name)\(midi / 12 - 1)", frequency: frequency, isBlack: isBlack,
                                 // A black key straddles the line before the next white key.
                                 minX: isBlack ? left - width * 0.3 : left,
                                 maxX: isBlack ? left + width * 0.3 : left + width))
            if !isBlack { white += 1 }
        }
        self.keys = keys
    }

    public func key(atX x: Double) -> PianoKey? {
        keys.first { $0.isBlack && x >= $0.minX && x <= $0.maxX }
            ?? keys.first { !$0.isBlack && x >= $0.minX && x <= $0.maxX }
    }
}

/// A fingertip plays when it taps down across the top of the keyboard, and again only after lifting.
public struct PianoDetector: Sendable {
    private var last: [Int: (tip: Point, time: Double)] = [:]
    let minSpeed = 0.25

    public init() {}

    public mutating func update(finger: Int, tip: Point, time: Double, keyboard: PianoKeyboard) -> PianoKey? {
        defer { last[finger] = (tip, time) }
        guard let previous = last[finger], time > previous.time, time - previous.time < 0.25,
              previous.tip.y < keyboard.top, tip.y >= keyboard.top, tip.y <= keyboard.bottom,
              (tip.y - previous.tip.y) / (time - previous.time) > minSpeed
        else { return nil }
        return keyboard.key(atX: tip.x)
    }
}
