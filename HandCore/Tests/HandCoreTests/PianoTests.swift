import Testing
@testable import HandCore

@Suite struct PianoTests {
    let keys = PianoKeyboard(minX: 0, maxX: 1, top: 0.6, bottom: 0.9)

    @Test func layoutHasTenWhiteKeysAndSevenBlack() {
        #expect(keys.keys.filter { !$0.isBlack }.count == 10)
        #expect(keys.keys.filter(\.isBlack).count == 7)
    }
    @Test func positionPicksTheKey() {
        #expect(keys.key(atX: 0.05)?.name == "C4")
        #expect(keys.key(atX: 0.1)?.name == "C#4")   // on the boundary between C and D
        #expect(keys.key(atX: 0.3)?.name == "E4")    // no black key between E and F
        #expect(keys.key(atX: 0.99)?.name == "E5")
        #expect(keys.key(atX: 1.2) == nil)
    }
    @Test func middleAIs440() {
        #expect(abs(keys.keys.first { $0.name == "A4" }!.frequency - 440) < 0.01)
    }
    @Test func tappingDownPlaysOnceUntilLifted() {
        var d = PianoDetector()
        _ = d.update(finger: 1, tip: Point(0.05, 0.55), time: 0, keyboard: keys)
        #expect(d.update(finger: 1, tip: Point(0.05, 0.63), time: 0.033, keyboard: keys)?.name == "C4")
        #expect(d.update(finger: 1, tip: Point(0.05, 0.66), time: 0.066, keyboard: keys) == nil)
        _ = d.update(finger: 1, tip: Point(0.05, 0.55), time: 0.1, keyboard: keys)
        #expect(d.update(finger: 1, tip: Point(0.05, 0.63), time: 0.133, keyboard: keys) != nil)
    }
    @Test func creepingAcrossTheEdgeIsSilent() {
        var d = PianoDetector()
        _ = d.update(finger: 1, tip: Point(0.05, 0.599), time: 0, keyboard: keys)
        #expect(d.update(finger: 1, tip: Point(0.05, 0.601), time: 0.1, keyboard: keys) == nil)
    }
}
