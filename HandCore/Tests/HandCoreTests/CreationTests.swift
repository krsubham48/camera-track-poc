import Foundation
import ImageIO
import Testing
@testable import HandCore

@Suite struct CreationTests {
    @Test func pullingHandsApartScalesUp() {
        let t = TwoHandTransform(startA: Point(0.4, 0.5), startB: Point(0.6, 0.5), a: Point(0.3, 0.5), b: Point(0.7, 0.5))
        #expect(abs(t.scale - 2) < 1e-9 && abs(t.rotation) < 1e-9)
    }
    @Test func turningHandsRotates() {
        let t = TwoHandTransform(startA: Point(0.4, 0.5), startB: Point(0.6, 0.5), a: Point(0.5, 0.4), b: Point(0.5, 0.6))
        #expect(abs(t.scale - 1) < 1e-9)
        #expect(abs(t.rotation - .pi / 2) < 1e-9)   // stage coordinates, y downwards
    }
    @Test func turningPastHalfATurnStaysShort() {
        let t = TwoHandTransform(startA: Point(0.6, 0.51), startB: Point(0.4, 0.49), a: Point(0.6, 0.49), b: Point(0.4, 0.51))
        #expect(abs(t.rotation) < 0.3)
    }
    @Test func sketchExportsAPNGOfTheStage() throws {
        var s = Sketch()
        s.pen(hand: 1, at: Point(0.2, 0.2), down: true, color: 0)
        s.pen(hand: 1, at: Point(1.4, 0.8), down: true, color: 0)
        let data = try #require(s.pngData(aspect: 1.6, height: 500, palette: [(0, 1, 1)]))
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(image.width == 800 && image.height == 500)
    }
    @Test func emptySketchExportsNothing() {
        #expect(Sketch().pngData(aspect: 1.6, height: 500, palette: [(0, 1, 1)]) == nil)
    }
}

@Suite struct TuningTests {
    @Test func pinchThresholdIsAdjustable() {
        var hand = makeHand()
        hand.joints[.thumbTip] = hand.joints[.indexTip]! + Point(hand.size * 0.45, 0)
        var strict = GestureRecognizer(), loose = GestureRecognizer(pinchThreshold: 0.55)
        #expect(strict.recognize(hand) != .pinch)
        #expect(loose.recognize(hand) == .pinch)
    }
    @Test func drumSensitivityIsAdjustable() {
        let pad = DrumPad(sound: .snare, center: Point(0.5, 0.7), radius: 0.12)
        var gentle = DrumHitDetector(minSpeed: 0.3)
        _ = gentle.update(key: 1, tip: Point(0.5, 0.64), time: 0, pads: [pad])
        #expect(gentle.update(key: 1, tip: Point(0.5, 0.66), time: 0.033, pads: [pad]) != nil)
    }
    @Test func pianoNoteIsAudibleAndBounded() {
        let s = Synth.key(frequency: 440, sampleRate: 44100)
        #expect(s.map { abs($0) }.max()! > 0.2 && s.allSatisfy { abs($0) <= 1 })
        #expect(abs(s.last!) < 0.02)
    }
}
