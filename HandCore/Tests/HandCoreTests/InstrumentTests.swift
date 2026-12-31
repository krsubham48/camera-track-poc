import Testing
@testable import HandCore

@Suite struct InstrumentTests {
    let guitar = StringSet(minX: 0.8, maxX: 1.6, ys: [0.3, 0.4, 0.5, 0.6, 0.7, 0.8])

    @Test func strumAcrossSeveralStringsInOrder() {
        #expect(guitar.crossed(from: Point(1, 0.35), to: Point(1, 0.65)) == [1, 2, 3])
        #expect(guitar.crossed(from: Point(1, 0.65), to: Point(1, 0.35)) == [3, 2, 1])
    }
    @Test func movementBesideStringsIsSilent() {
        #expect(guitar.crossed(from: Point(0.2, 0.2), to: Point(0.2, 0.9)).isEmpty)
    }
    @Test func chordsHaveSixStringsAndKnownPitches() {
        let c = Chord.all.first { $0.name == "C" }!
        #expect(c.frequencies.count == 6)
        #expect(c.frequencies[0] == nil)                       // low E is muted in open C
        #expect(abs(c.frequencies[1]! - 130.81) < 0.5)         // C3
        let e = Chord.all.first { $0.name == "Em" }!
        #expect(abs(e.frequencies[0]! - 82.41) < 0.1)          // E2
    }
    let pad = DrumPad(sound: .snare, center: Point(0.5, 0.7), radius: 0.12)

    @Test func fastDownwardStrikeHits() {
        var d = DrumHitDetector()
        _ = d.update(key: 1, tip: Point(0.5, 0.50), time: 0, pads: [pad])
        let hit = d.update(key: 1, tip: Point(0.5, 0.66), time: 0.033, pads: [pad])
        #expect(hit?.sound == .snare)
        #expect((hit?.strength ?? 0) > 0)
    }
    @Test func oneStrikeHitsOnceUntilLifted() {
        var d = DrumHitDetector()
        _ = d.update(key: 1, tip: Point(0.5, 0.50), time: 0, pads: [pad])
        _ = d.update(key: 1, tip: Point(0.5, 0.66), time: 0.033, pads: [pad])
        #expect(d.update(key: 1, tip: Point(0.5, 0.74), time: 0.066, pads: [pad]) == nil)
        _ = d.update(key: 1, tip: Point(0.5, 0.45), time: 0.2, pads: [pad])
        #expect(d.update(key: 1, tip: Point(0.5, 0.66), time: 0.233, pads: [pad]) != nil)
    }
    @Test func slowDriftIsSilent() {
        var d = DrumHitDetector()
        _ = d.update(key: 1, tip: Point(0.5, 0.60), time: 0, pads: [pad])
        #expect(d.update(key: 1, tip: Point(0.5, 0.62), time: 0.1, pads: [pad]) == nil)
    }
    @Test func thereminRisesLeftToRightAndLoudensUpward() {
        let t = Theremin(width: 1.6)
        #expect(abs(t.tone(at: Point(0, 1)).frequency - 220) < 0.1)
        #expect(abs(t.tone(at: Point(1.6, 0)).frequency - 880) < 0.1)
        #expect(t.tone(at: Point(1, 0.1)).amplitude > t.tone(at: Point(1, 0.9)).amplitude)
    }
    @Test func pluckIsAudibleAndDecays() {
        let s = Synth.pluck(frequency: 220, sampleRate: 44100, duration: 1.5)
        let head = s[0..<4000].map { abs($0) }.max()!
        let tail = s[(s.count - 4000)...].map { abs($0) }.max()!
        #expect(head > 0.2 && head <= 1)
        #expect(tail < head * 0.5)
    }
    @Test func everyDrumRendersWithinRange() {
        for sound in DrumSound.allCases {
            let s = Synth.drum(sound, sampleRate: 44100)
            #expect(s.map { abs($0) }.max()! > 0.1, "\(sound) is silent")
            #expect(s.allSatisfy { abs($0) <= 1 })
        }
    }
}
