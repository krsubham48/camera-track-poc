import Foundation
import simd

/// A point on the stage: x in 0...aspect (left to right), y in 0...1 (top to bottom).
/// One unit is the stage height on both axes, so distances are isotropic.
public typealias Point = SIMD2<Double>

public enum HandJoint: CaseIterable, Sendable {
    case wrist
    case thumbCMC, thumbMP, thumbIP, thumbTip
    case indexMCP, indexPIP, indexDIP, indexTip
    case middleMCP, middlePIP, middleDIP, middleTip
    case ringMCP, ringPIP, ringDIP, ringTip
    case littleMCP, littlePIP, littleDIP, littleTip
}

public enum Finger: CaseIterable, Sendable {
    case thumb, index, middle, ring, little

    /// Base to tip.
    public var joints: [HandJoint] {
        switch self {
        case .thumb: [.thumbCMC, .thumbMP, .thumbIP, .thumbTip]
        case .index: [.indexMCP, .indexPIP, .indexDIP, .indexTip]
        case .middle: [.middleMCP, .middlePIP, .middleDIP, .middleTip]
        case .ring: [.ringMCP, .ringPIP, .ringDIP, .ringTip]
        case .little: [.littleMCP, .littlePIP, .littleDIP, .littleTip]
        }
    }
}

public struct Hand: Sendable, Identifiable {
    public var id: Int
    public var joints: [HandJoint: Point]

    public init(id: Int, joints: [HandJoint: Point]) {
        self.id = id
        self.joints = joints
    }

    public subscript(_ joint: HandJoint) -> Point? { joints[joint] }

    /// Wrist to middle knuckle: the yardstick that makes gestures independent of distance.
    public var size: Double {
        guard let w = joints[.wrist], let m = joints[.middleMCP] else { return 0.1 }
        return max(simd_distance(w, m), 0.01)
    }

    public var indexTip: Point? { joints[.indexTip] }

    public var pinchPoint: Point? {
        guard let a = joints[.thumbTip], let b = joints[.indexTip] else { return nil }
        return (a + b) / 2
    }
}

/// Keeps a stable id per hand between frames by matching wrists to their nearest predecessor.
public struct IdentityTracker: Sendable {
    private var previous: [Int: Point] = [:]
    private var nextID = 0

    public init() {}

    public mutating func assign(_ detections: [[HandJoint: Point]]) -> [Hand] {
        var free = previous
        var hands: [Hand] = []
        for joints in detections {
            let wrist = joints[.wrist] ?? joints.values.first ?? .zero
            let nearest = free.min { simd_distance($0.value, wrist) < simd_distance($1.value, wrist) }
            let id: Int
            if let nearest, simd_distance(nearest.value, wrist) < 0.35 {
                id = nearest.key
                free[id] = nil
            } else {
                nextID += 1
                id = nextID
            }
            hands.append(Hand(id: id, joints: joints))
        }
        previous = Dictionary(uniqueKeysWithValues: hands.map { ($0.id, $0.joints[.wrist] ?? .zero) })
        return hands
    }
}
