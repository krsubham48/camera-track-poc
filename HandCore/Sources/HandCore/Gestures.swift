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

    public mutating func recognize(_ hand: Hand) -> HandGesture {
        if let thumb = hand[.thumbTip], let index = hand[.indexTip] {
            // Separate enter and exit thresholds stop the pen flickering on the boundary.
            pinching = simd_distance(thumb, index) / hand.size < (pinching ? pinchThreshold + 0.15 : pinchThreshold)
        } else {
            pinching = false
        }
        let out = Set([Finger.index, .middle, .ring, .little].filter { Self.isExtended($0, in: hand) })
        // A fist also brings thumb and index together, so it needs ruling out first.
        if out.isEmpty && !Self.isExtended(.index, in: hand) && !pinching { return .fist }
        if pinching { return .pinch }
        if out == [.index] { return .point }
        if out == [.index, .middle] { return .twoFingers }
        if out.count == 4 { return .openPalm }
        return .other
    }
}

/// Decides when one hand is drawing: while it pinches, or points with a single index finger.
public struct PenControl: Sendable {
    private enum Mode { case idle, drawing, selecting }
    private var mode = Mode.idle

    public init() {}

    /// Where the pen is down, or `nil` while it is up. `overControl`: the index tip is on a button.
    public mutating func update(_ gesture: HandGesture, hand: Hand, overControl: Bool) -> Point? {
        switch gesture {
        case .pinch:
            mode = .drawing
            return hand.pinchPoint
        case .point:
            // Pointing is also how buttons are pressed, so a point that begins on one never draws.
            if mode == .idle { mode = overControl ? .selecting : .drawing }
            return mode == .drawing ? hand.indexTip : nil
        default:
            mode = .idle
            return nil
        }
    }
}
