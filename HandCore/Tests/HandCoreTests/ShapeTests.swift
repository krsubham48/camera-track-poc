import Testing
import Foundation
@testable import HandCore

private func polyline(_ corners: [Point], steps: Int = 20) -> [Point] {
    zip(corners, corners.dropFirst()).flatMap { a, b in
        (0..<steps).map { a + (b - a) * (Double($0) / Double(steps)) }
    } + [corners.last!]
}

@Suite struct ShapeTests {
    @Test func circle() {
        let pts = (0...60).map { i -> Point in
            let t = Double(i) / 60 * 2 * .pi
            return Point(0.5 + 0.2 * cos(t), 0.5 + 0.2 * sin(t))
        }
        guard case let .sphere(center, radius) = ShapeClassifier.classify(pts) else { Issue.record("not a sphere"); return }
        #expect(abs(center.x - 0.5) < 0.02)
        #expect(abs(radius - 0.2) < 0.02)
    }
    @Test func square() {
        let pts = polyline([Point(0.2, 0.2), Point(0.6, 0.2), Point(0.6, 0.6), Point(0.2, 0.6), Point(0.2, 0.2)])
        guard case let .box(_, w, h) = ShapeClassifier.classify(pts) else { Issue.record("not a box"); return }
        #expect(abs(w - 0.4) < 0.02 && abs(h - 0.4) < 0.02)
    }
    @Test func triangle() {
        let pts = polyline([Point(0.4, 0.2), Point(0.6, 0.6), Point(0.2, 0.6), Point(0.4, 0.2)])
        guard case .cone = ShapeClassifier.classify(pts) else { Issue.record("not a cone: \(String(describing: ShapeClassifier.classify(pts)))"); return }
    }
    @Test func line() {
        let pts = polyline([Point(0.2, 0.2), Point(0.8, 0.5)])
        guard case let .rod(_, length, angle) = ShapeClassifier.classify(pts) else { Issue.record("not a rod"); return }
        #expect(abs(length - 0.67) < 0.02)
        #expect(abs(angle - atan2(0.3, 0.6)) < 0.02)
    }
    @Test func starBecomesPrismOfItsOutline() {
        let corners = (0...10).map { i -> Point in
            let t = Double(i) / 10 * 2 * .pi
            let r = i % 2 == 0 ? 0.25 : 0.1
            return Point(0.5 + r * cos(t), 0.5 + r * sin(t))
        }
        guard case let .prism(_, outline) = ShapeClassifier.classify(polyline(corners)) else { Issue.record("not a prism"); return }
        #expect(outline.count >= 6)
    }
    @Test func tinyScribbleIsIgnored() {
        #expect(ShapeClassifier.classify([Point(0.5, 0.5), Point(0.51, 0.5)]) == nil)
    }
}
