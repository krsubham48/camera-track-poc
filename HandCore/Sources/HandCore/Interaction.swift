import Foundation

/// Hands-free "click": hold a fingertip on a target to activate it.
public struct DwellSelector: Sendable {
    public var duration: Double
    public private(set) var target: String?
    public private(set) var progress = 0.0
    private var start = 0.0
    private var fired = false

    public init(duration: Double = 0.8) { self.duration = duration }

    public mutating func update(target new: String?, time: Double) -> String? {
        if new != target {
            (target, start, fired) = (new, time, false)
        }
        guard new != nil, !fired else {
            progress = 0
            return nil
        }
        progress = min((time - start) / duration, 1)
        guard progress >= 1 else { return nil }
        fired = true
        progress = 0
        return new
    }
}

public struct Sketch: Sendable {
    public struct Stroke: Sendable {
        public var points: [Point]
        public var color: Int
    }

    public private(set) var strokes: [Stroke] = []
    private var active: [Int: Int] = [:] // hand id -> stroke index

    public init() {}

    public mutating func pen(hand: Int, at point: Point, down: Bool, color: Int) {
        guard down else {
            active[hand] = nil
            return
        }
        if let i = active[hand] {
            strokes[i].points.append(point)
        } else {
            active[hand] = strokes.count
            strokes.append(Stroke(points: [point], color: color))
        }
    }

    public mutating func undo() {
        guard !strokes.isEmpty else { return }
        strokes.removeLast()
        active = active.filter { $0.value < strokes.count }
    }

    public mutating func clear() {
        strokes = []
        active = [:]
    }
}

/// Maps stage points onto the z = 0 plane of the 3D scene.
public struct WorldMapping: Sendable {
    public var aspect, height: Double

    public init(aspect: Double, height: Double) { (self.aspect, self.height) = (aspect, height) }

    public func world(_ p: Point) -> SIMD2<Double> {
        SIMD2((p.x - aspect / 2) * height, (0.5 - p.y) * height)
    }
}

/// Whether a pinch lands on a solid, given its offset from the centre in world units.
public enum Reach {
    public static func touches(_ offset: SIMD2<Double>, halfExtents: SIMD2<Double>) -> Bool {
        abs(offset.x) <= halfExtents.x + 0.08 && abs(offset.y) <= halfExtents.y + 0.08
    }
}
