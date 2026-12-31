import Foundation
import simd

/// A solid recognised from an air-drawn stroke, in stage units.
public enum SolidShape: Sendable {
    case sphere(center: Point, radius: Double)
    case box(center: Point, width: Double, height: Double)
    case cone(center: Point, width: Double, height: Double)
    /// `angle` is measured in stage coordinates (y downwards).
    case rod(center: Point, length: Double, angle: Double)
    /// `outline` is relative to `center`.
    case prism(center: Point, outline: [Point])
}

public enum ShapeClassifier {
    public static func classify(_ points: [Point]) -> SolidShape? {
        guard points.count > 1, let first = points.first, let last = points.last else { return nil }
        var lo = first, hi = first
        for p in points {
            lo = simd_min(lo, p)
            hi = simd_max(hi, p)
        }
        let size = hi - lo
        let diagonal = simd_length(size)
        guard diagonal > 0.08 else { return nil }
        let center = (lo + hi) / 2
        let length = zip(points, points.dropFirst()).reduce(0) { $0 + simd_distance($1.0, $1.1) }
        let chord = simd_distance(first, last)

        if chord > length * 0.9 {
            let d = last - first
            return .rod(center: (first + last) / 2, length: chord, angle: atan2(d.y, d.x))
        }

        var area = 0.0
        for (a, b) in zip(points, points.dropFirst() + [first]) {
            area += a.x * b.y - b.x * a.y
        }
        area = abs(area) / 2
        let perimeter = length + chord
        let circularity = 4 * .pi * area / (perimeter * perimeter)
        if circularity > 0.83 {
            return .sphere(center: center, radius: (size.x + size.y) / 4)
        }

        let corners = corners(of: points, tolerance: diagonal * 0.07)
        let fill = area / max(size.x * size.y, 1e-9)
        if corners.count == 3 {
            return .cone(center: center, width: size.x, height: size.y)
        }
        if corners.count == 4 && fill > 0.75 {
            return .box(center: center, width: size.x, height: size.y)
        }
        guard corners.count >= 3 else { return .sphere(center: center, radius: diagonal / 3) }
        return .prism(center: center, outline: corners.map { $0 - center })
    }

    /// Ramer-Douglas-Peucker on a closed loop.
    static func corners(of points: [Point], tolerance: Double) -> [Point] {
        // Split the loop at the point farthest from the start so both halves have a real baseline.
        let start = points[0]
        let split = points.indices.max { simd_distance(points[$0], start) < simd_distance(points[$1], start) }!
        var loop = simplify(points[0...split], tolerance)
        loop += simplify((Array(points[split...]) + [start])[...], tolerance).dropFirst()
        loop.removeLast()
        // Where the pen started is often mid-edge, so drop vertices that are nearly straight.
        var i = 0
        while loop.count > 3 && i < loop.count {
            let a = loop[(i + loop.count - 1) % loop.count], b = loop[(i + 1) % loop.count]
            if distance(loop[i], fromSegment: a, b) < tolerance {
                loop.remove(at: i)
                i = 0
            } else {
                i += 1
            }
        }
        return loop
    }

    private static func simplify(_ points: ArraySlice<Point>, _ tolerance: Double) -> [Point] {
        guard points.count > 2, let a = points.first, let b = points.last else { return Array(points) }
        var worst = points.startIndex, worstDistance = 0.0
        for i in points.indices {
            let d = distance(points[i], fromSegment: a, b)
            if d > worstDistance { (worst, worstDistance) = (i, d) }
        }
        guard worstDistance > tolerance else { return [a, b] }
        return simplify(points[...worst], tolerance).dropLast() + simplify(points[worst...], tolerance)
    }

    private static func distance(_ p: Point, fromSegment a: Point, _ b: Point) -> Double {
        let ab = b - a
        let t = min(max(simd_dot(p - a, ab) / max(simd_length_squared(ab), 1e-12), 0), 1)
        return simd_distance(p, a + ab * t)
    }
}
