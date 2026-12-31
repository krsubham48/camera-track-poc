import simd

public enum HandGesture: String, Sendable {
    case pinch, point, openPalm, fist, other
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
        if out.count == 4 { return .openPalm }
        return .other
    }
}
