import Testing
@testable import HandCore

@Suite struct GestureTests {
    @Test func openPalm() {
        var r = GestureRecognizer()
        #expect(r.recognize(makeHand()) == .openPalm)
    }
    @Test func fist() {
        var r = GestureRecognizer()
        #expect(r.recognize(makeHand(extended: [])) == .fist)
    }
    @Test func point() {
        var r = GestureRecognizer()
        #expect(r.recognize(makeHand(extended: [.index])) == .point)
    }
    @Test func pinch() {
        var r = GestureRecognizer()
        #expect(r.recognize(makeHand(pinched: true)) == .pinch)
    }
    @Test func pinchHoldsThroughSmallSeparation() {
        var r = GestureRecognizer()
        _ = r.recognize(makeHand(pinched: true))
        var hand = makeHand()
        // gap between the enter (0.35) and exit (0.5) thresholds, in hand sizes
        hand.joints[.thumbTip] = hand.joints[.indexTip]! + Point(hand.size * 0.42, 0)
        #expect(r.recognize(hand) == .pinch)
        var fresh = GestureRecognizer()
        #expect(fresh.recognize(hand) != .pinch)
    }
    @Test func identitiesFollowHandsWhenOrderSwaps() {
        var tracker = IdentityTracker()
        let a = makeHand(at: Point(0.3, 0.8)), b = makeHand(at: Point(1.4, 0.8))
        let first = tracker.assign([a.joints, b.joints])
        let second = tracker.assign([b.joints, a.joints])
        #expect(first[0].id == second[1].id)
        #expect(first[1].id == second[0].id)
        #expect(first[0].id != first[1].id)
    }
    @Test func filterSettlesAndDampsJitter() {
        var f = OneEuroFilter()
        var out = 0.0
        for i in 0..<60 { out = f.filter(1 + (i % 2 == 0 ? 0.01 : -0.01), at: Double(i) / 30) }
        #expect(abs(out - 1) < 0.006)
    }
}
