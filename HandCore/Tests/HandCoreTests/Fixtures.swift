@testable import HandCore

/// Builds a synthetic upright hand. Extended fingers reach far from the wrist, curled ones fold back.
func makeHand(id: Int = 0, at wrist: Point = Point(0.5, 0.8), extended: Set<Finger> = Set(Finger.allCases), pinched: Bool = false) -> Hand {
    var joints: [HandJoint: Point] = [.wrist: wrist]
    let columns: [Finger: Double] = [.thumb: -0.09, .index: -0.035, .middle: 0, .ring: 0.035, .little: 0.07]
    for finger in Finger.allCases {
        let x = wrist.x + columns[finger]!
        let isOut = extended.contains(finger)
        let reach: [Double] = isOut ? [0.06, 0.12, 0.17, 0.22] : [0.06, 0.12, 0.09, 0.07]
        for (joint, r) in zip(finger.joints, reach) {
            joints[joint] = Point(x, wrist.y - r)
        }
    }
    if pinched {
        joints[.thumbTip] = joints[.indexTip]! + Point(0.01, 0)
    }
    return Hand(id: id, joints: joints)
}
