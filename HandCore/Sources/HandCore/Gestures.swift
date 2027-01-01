import simd

public enum HandGesture: String, Sendable {
    case pinch, point, twoFingers, openPalm, fist, other
}

public struct GestureRecognizer: Sendable {
    private var pinching = false
    /// Thumb-to-index gap, in hand sizes, that starts a pinch. It ends 0.15 further out.
    public var pinchThreshold: Double

    public init(pinchThreshold: Double = 0.35) { self.pinchThreshold = pinchThreshold }

    public static func isExtended(_ finger: Finger, in hand: Hand) -> Bool {
        let joints = finger.joints
        guard let wrist = hand[.wrist], let tip = hand[joints[3]], let middle = hand[joints[1]] else { return false }
        return simd_distance(wrist, tip) > simd_distance(wrist, middle) * 1.15
    }

    /// An index tip folded back into the palm, as in a fist.
    private static func isIndexTucked(_ hand: Hand) -> Bool {
        guard let wrist = hand[.wrist], let knuckle = hand[.indexMCP], let tip = hand[.indexTip] else { return false }
        return simd_distance(wrist, tip) < simd_distance(wrist, knuckle) * 1.2
    }

    public mutating func recognize(_ hand: Hand) -> HandGesture {
        if let thumb = hand[.thumbTip], let index = hand[.indexTip] {
            // Separate enter and exit thresholds stop the pen flickering on the boundary.
            // A thumb resting on a tucked index touches it too, but that is no pinch.
            pinching = simd_distance(thumb, index) / hand.size < (pinching ? pinchThreshold + 0.15 : pinchThreshold)
                && !Self.isIndexTucked(hand)
        } else {
            pinching = false
        }
        if pinching { return .pinch }
        let out = hand.extendedFingers
        if out.isEmpty { return .fist }
        if out.count == 1 { return .point }
        if out == [.index, .middle] { return .twoFingers }
        if out.count == 4 { return .openPalm }
        return .other
    }
}

extension Hand {
    /// Which of the four fingers are out. The thumb is too unreliable to count.
    var extendedFingers: [Finger] {
        [Finger.index, .middle, .ring, .little].filter { GestureRecognizer.isExtended($0, in: self) }
    }

    /// The finger being pointed with: the only one out, otherwise the index.
    public var pointingFinger: Finger {
        let out = extendedFingers
        return out.count == 1 ? out[0] : .index
    }

    public var pointerTip: Point? { joints[pointingFinger.joints[3]] }
}

/// Decides when one hand is drawing: while it pinches, or points with a single finger.
/// A new stroke waits for the pose to be held, so nothing draws while the hand is still changing shape.
public struct PenControl: Sendable {
    private enum Mode {
        case idle
        case settling(Finger?, since: Double) // a nil finger is a pinch
        case drawing(Finger?)
        case selecting(Finger)
    }
    private var mode = Mode.idle
    private let delay: Double

    public init(delay: Double = 0.25) { self.delay = delay }

    /// Where the pen is down, or `nil` while it is up. `overControl`: the pointing tip is on a button.
    public mutating func update(_ gesture: HandGesture, hand: Hand, overControl: Bool, at time: Double) -> Point? {
        switch gesture {
        case .pinch:
            switch mode {
            case .drawing: mode = .drawing(nil)
            case .settling(nil, let since): settle(nil, since: since, at: time)
            default: settle(nil, since: time, at: time)
            }
        case .point:
            let finger = hand.pointingFinger
            // Pointing is also how buttons are pressed, so a point that meets one before drawing never draws.
            switch mode {
            case .drawing(let held) where held == finger || (held == nil && finger == .index):
                mode = .drawing(finger)
            case .selecting(finger):
                break
            case .settling(finger, let since):
                if overControl { mode = .selecting(finger) } else { settle(finger, since: since, at: time) }
            default:
                if overControl { mode = .selecting(finger) } else { settle(finger, since: time, at: time) }
            }
        default:
            mode = .idle
        }
        guard case .drawing(let finger) = mode else { return nil }
        return finger == nil ? hand.pinchPoint : hand.pointerTip
    }

    private mutating func settle(_ finger: Finger?, since: Double, at time: Double) {
        mode = time - since >= delay ? .drawing(finger) : .settling(finger, since: since)
    }
}
