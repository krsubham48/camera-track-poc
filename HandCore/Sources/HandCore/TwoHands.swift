import Foundation
import simd

/// How two pinches have stretched and turned since they took hold.
public struct TwoHandTransform: Sendable {
    public var scale: Double
    /// Radians in stage coordinates (y downwards), within -pi...pi.
    public var rotation: Double

    public init(startA: Point, startB: Point, a: Point, b: Point) {
        let before = startB - startA, after = b - a
        scale = simd_length(after) / max(simd_length(before), 0.01)
        let turn = atan2(after.y, after.x) - atan2(before.y, before.x)
        rotation = atan2(sin(turn), cos(turn))
    }
}
