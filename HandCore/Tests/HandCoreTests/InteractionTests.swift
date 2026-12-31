import Testing
@testable import HandCore

@Suite struct InteractionTests {
    @Test func dwellFiresOnceAfterHolding() {
        var d = DwellSelector(duration: 0.8)
        #expect(d.update(target: "a", time: 0) == nil)
        #expect(d.update(target: "a", time: 0.5) == nil)
        #expect(d.progress > 0.5)
        #expect(d.update(target: "a", time: 0.81) == "a")
        #expect(d.update(target: "a", time: 2) == nil)
    }
    @Test func dwellResetsWhenLeaving() {
        var d = DwellSelector(duration: 0.8)
        _ = d.update(target: "a", time: 0)
        _ = d.update(target: nil, time: 0.5)
        #expect(d.update(target: "a", time: 0.9) == nil)
    }
    @Test func pinchDrawsOneStrokePerHandAndUndoRemovesIt() {
        var s = Sketch()
        s.pen(hand: 1, at: Point(0.1, 0.1), down: true, color: 2)
        s.pen(hand: 2, at: Point(0.9, 0.9), down: true, color: 0)
        s.pen(hand: 1, at: Point(0.2, 0.2), down: true, color: 2)
        s.pen(hand: 1, at: Point(0.2, 0.2), down: false, color: 2)
        s.pen(hand: 1, at: Point(0.5, 0.5), down: true, color: 3)
        #expect(s.strokes.count == 3)
        #expect(s.strokes[0].points.count == 2)
        s.undo()
        #expect(s.strokes.count == 2)
        s.clear()
        #expect(s.strokes.isEmpty)
    }
    @Test func worldMappingCentresAndFlipsY() {
        let m = WorldMapping(aspect: 16.0 / 9, height: 9)
        let c = m.world(Point(8.0 / 9, 0.5))
        #expect(abs(c.x) < 1e-9 && abs(c.y) < 1e-9)
        let tl = m.world(Point(0, 0))
        #expect(abs(tl.x + 8) < 1e-9 && abs(tl.y - 4.5) < 1e-9)
    }
}

@Suite struct GrabTests {
    @Test func pinchBesideASolidDoesNotGrabIt() {
        // A cone 0.96 x 0.8: a pinch 0.8 to its right is clear of it, though inside its bounding sphere plus margin.
        #expect(!Reach.touches(SIMD2(0.8, 0.2), halfExtents: SIMD2(0.48, 0.4)))
        #expect(Reach.touches(SIMD2(0.5, -0.3), halfExtents: SIMD2(0.48, 0.4)))
    }
}
