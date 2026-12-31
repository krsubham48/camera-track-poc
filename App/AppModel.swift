import AVFoundation
import HandCore
import Observation
import QuartzCore
import SwiftUI
import simd

enum Activity: String, CaseIterable {
    case sketch = "Sketch"
    case shapes = "3D Shapes"
    case guitar = "Guitar"
    case drums = "Drums"
    case theremin = "Theremin"

    var help: String {
        switch self {
        case .sketch: "Pinch thumb and index to draw. Hold an open palm to clear."
        case .shapes: "Pinch empty space and draw a circle, square, triangle, line or any outline. Pinch a solid to grab and throw it. Point to poke, fist to bat."
        case .guitar: "Touch a chord with one hand and sweep a fingertip across the strings with the other."
        case .drums: "Strike down onto a pad with your index fingers."
        case .theremin: "Left to right sets pitch, height sets volume. Make a fist to go quiet."
        }
    }
}

struct TrackedHand: Identifiable {
    var hand: Hand
    var gesture: HandGesture
    var id: Int { hand.id }
}

/// An on-screen control: click it, or hold a fingertip over it.
struct Zone: Identifiable {
    var id: String
    var title: String
    var rect: CGRect // stage units
    var tint: Color = .white
    var selected = false
    var instant = false // fires on touch, without dwelling
    var action: () -> Void
}

struct Flash {
    var sound: DrumSound
    var time: Double
}

@MainActor @Observable
final class AppModel {
    static let palette: [Color] = [.cyan, .pink, .yellow, .green, .white]
    static let mouseID = -1

    var activity = Activity.sketch {
        didSet { if oldValue != activity { leave(oldValue) } }
    }
    var aspect = 16.0 / 9
    var hands: [TrackedHand] = []
    var cameraMessage: String? = "Starting camera…"
    var sketch = Sketch()
    var color = 0
    var chord = Chord.all[0]
    var vibration: [Int: Double] = [:] // string index -> time plucked
    var flashes: [Flash] = []
    var shapeDrafts: [Int: [Point]] = [:]
    var dwells: [Int: DwellSelector] = [:]

    @ObservationIgnored let camera = Camera()
    @ObservationIgnored let audio = Audio()
    @ObservationIgnored let world = ShapesWorld()
    @ObservationIgnored private var tracker = IdentityTracker()
    @ObservationIgnored private var recognizers: [Int: GestureRecognizer] = [:]
    @ObservationIgnored private var filters: [Int: [HandJoint: (x: OneEuroFilter, y: OneEuroFilter)]] = [:]
    @ObservationIgnored private var drumDetector = DrumHitDetector()
    @ObservationIgnored private var lastTips: [Int: Point] = [:]
    @ObservationIgnored private var palmSince: Double?
    @ObservationIgnored private var cameraHands: [TrackedHand] = []
    @ObservationIgnored private var mouseHand: TrackedHand?
    @ObservationIgnored private var started = false

    func start() async {
        guard !started else { return }
        started = true
        do {
            let detections = try await camera.start()
            cameraMessage = nil
            for await detection in detections { receive(detection) }
        } catch {
            cameraMessage = error.localizedDescription
        }
    }

    // MARK: Input

    private func receive(_ detection: Detection) {
        if abs(aspect - detection.aspect) > 0.001 { aspect = detection.aspect }
        let now = CACurrentMediaTime()
        cameraHands = tracker.assign(detection.joints).map { raw in
            var hand = raw
            var bank = filters[raw.id] ?? [:]
            for (joint, p) in raw.joints {
                var f = bank[joint] ?? (OneEuroFilter(), OneEuroFilter())
                hand.joints[joint] = Point(f.x.filter(p.x, at: now), f.y.filter(p.y, at: now))
                bank[joint] = f
            }
            filters[raw.id] = bank
            var recognizer = recognizers[raw.id] ?? GestureRecognizer()
            let gesture = recognizer.recognize(hand)
            recognizers[raw.id] = recognizer
            return TrackedHand(hand: hand, gesture: gesture)
        }
        let alive = Set(cameraHands.map(\.id))
        filters = filters.filter { alive.contains($0.key) }
        recognizers = recognizers.filter { alive.contains($0.key) }
        update(at: now)
    }

    /// The pointer acts as one fingertip; holding the button is a pinch. `nil` means it left the stage.
    func mouse(_ point: Point?, down: Bool) {
        mouseHand = point.map { p in
            let joints: [HandJoint: Point] = [.indexTip: p, .thumbTip: p, .wrist: p + Point(0, 0.2), .middleMCP: p + Point(0, 0.1)]
            return TrackedHand(hand: Hand(id: Self.mouseID, joints: joints), gesture: down ? .pinch : .other)
        }
        update(at: CACurrentMediaTime())
    }

    // MARK: Per frame

    private func update(at now: Double) {
        hands = cameraHands + [mouseHand].compactMap { $0 }
        updateDwells(at: now)
        let alive = Set(hands.map(\.id))

        switch activity {
        case .sketch: updateSketch(at: now, alive: alive)
        case .shapes: updateShapes(at: now, alive: alive)
        case .guitar: updateGuitar(at: now)
        case .drums: updateDrums(at: now)
        case .theremin: updateTheremin()
        }
        lastTips = Dictionary(uniqueKeysWithValues: hands.compactMap { t in t.hand.indexTip.map { (t.id, $0) } })
    }

    private func updateDwells(at now: Double) {
        let zones = zones
        var next: [Int: DwellSelector] = [:]
        for tracked in hands where tracked.id != Self.mouseID && tracked.gesture != .pinch && tracked.gesture != .fist {
            guard let tip = tracked.hand.indexTip else { continue }
            let zone = zones.first { $0.rect.contains(CGPoint(x: tip.x, y: tip.y)) }
            var dwell = dwells[tracked.id] ?? DwellSelector()
            if let zone, zone.instant {
                if dwell.target != zone.id { zone.action() }
                _ = dwell.update(target: zone.id, time: now)
            } else if dwell.update(target: zone?.id, time: now) != nil {
                zone?.action()
            }
            next[tracked.id] = dwell
        }
        dwells = next
    }

    private func updateSketch(at now: Double, alive: Set<Int>) {
        for tracked in hands {
            guard let point = tracked.hand.pinchPoint else { continue }
            sketch.pen(hand: tracked.id, at: point, down: tracked.gesture == .pinch, color: color)
        }
        for id in lastTips.keys where !alive.contains(id) {
            sketch.pen(hand: id, at: .zero, down: false, color: color)
        }
        if hands.contains(where: { $0.gesture == .openPalm }) {
            let since = palmSince ?? now
            palmSince = since
            if now - since > 1.2 { sketch.clear() }
        } else {
            palmSince = nil
        }
    }

    private func updateShapes(at now: Double, alive: Set<Int>) {
        world.aspect = aspect
        for tracked in hands {
            let id = tracked.id
            if tracked.gesture == .pinch, let point = tracked.hand.pinchPoint {
                if world.isHolding(id) {
                    world.move(hand: id, to: point, handSize: tracked.hand.size, time: now)
                } else if shapeDrafts[id] != nil {
                    shapeDrafts[id]?.append(point)
                } else if !world.grab(hand: id, at: point, handSize: tracked.hand.size, time: now) {
                    shapeDrafts[id] = [point]
                }
            } else {
                finishShape(hand: id)
            }
        }
        for id in Set(shapeDrafts.keys).union(world.holders) where !alive.contains(id) {
            finishShape(hand: id)
        }
        world.setColliders(hands.flatMap { tracked -> [(Point, Double)] in
            switch tracked.gesture {
            case .point: tracked.hand.indexTip.map { [($0, 0.025)] } ?? []
            case .fist: tracked.hand[.middleMCP].map { [($0, tracked.hand.size * 0.7)] } ?? []
            default: []
            }
        })
    }

    private func finishShape(hand: Int) {
        world.release(hand: hand)
        if let draft = shapeDrafts.removeValue(forKey: hand), let shape = ShapeClassifier.classify(draft) {
            world.add(shape, color: NSColor(Self.palette[world.count % Self.palette.count]))
        }
    }

    var strings: StringSet {
        StringSet(minX: aspect * 0.42, maxX: aspect * 0.96, ys: (0..<6).map { 0.32 + Double($0) * 0.1 })
    }

    private func updateGuitar(at now: Double) {
        let strings = strings
        for tracked in hands {
            guard let tip = tracked.hand.indexTip, let last = lastTips[tracked.id] else { continue }
            for string in strings.crossed(from: last, to: tip) {
                if let frequency = chord.frequencies[string] {
                    audio.pluck(frequency)
                    vibration[string] = now
                }
            }
        }
    }

    var pads: [DrumPad] {
        let r = aspect * 0.105
        return [
            DrumPad(sound: .hihat, center: Point(aspect * 0.13, 0.55), radius: r),
            DrumPad(sound: .snare, center: Point(aspect * 0.32, 0.78), radius: r),
            DrumPad(sound: .kick, center: Point(aspect * 0.55, 0.85), radius: r),
            DrumPad(sound: .tom, center: Point(aspect * 0.76, 0.76), radius: r),
            DrumPad(sound: .crash, center: Point(aspect * 0.87, 0.48), radius: r),
        ]
    }

    private func updateDrums(at now: Double) {
        let pads = pads
        for tracked in hands {
            guard let tip = tracked.hand.indexTip else { continue }
            if let hit = drumDetector.update(key: tracked.id, tip: tip, time: now, pads: pads) {
                audio.drum(hit.sound, strength: hit.strength)
                flashes.append(Flash(sound: hit.sound, time: now))
            }
        }
        flashes.removeAll { now - $0.time > 0.25 }
    }

    private func updateTheremin() {
        let theremin = Theremin(width: aspect)
        audio.sustain(hands.compactMap { tracked in
            let silent = tracked.gesture == .fist || (tracked.id == Self.mouseID && tracked.gesture != .pinch)
            return silent ? nil : tracked.hand.indexTip.map { theremin.tone(at: $0) }
        })
    }

    private func leave(_ old: Activity) {
        audio.sustain([])
        for id in world.holders { world.release(hand: id) }
        shapeDrafts = [:]
        for tracked in hands { sketch.pen(hand: tracked.id, at: .zero, down: false, color: color) }
        palmSince = nil
    }

    // MARK: Controls

    var zones: [Zone] {
        let tabWidth = aspect * 0.17
        var zones = Activity.allCases.enumerated().map { i, item in
            Zone(id: item.rawValue, title: item.rawValue,
                 rect: CGRect(x: aspect * 0.065 + Double(i) * (tabWidth + aspect * 0.005), y: 0.02, width: tabWidth, height: 0.085),
                 selected: activity == item) { [unowned self] in activity = item }
        }
        func bottom(_ i: Int, _ title: String, tint: Color = .white, selected: Bool = false, _ action: @escaping () -> Void) -> Zone {
            Zone(id: "tool\(i)", title: title, rect: CGRect(x: 0.04 + Double(i) * 0.17, y: 0.88, width: 0.15, height: 0.09),
                 tint: tint, selected: selected, action: action)
        }
        switch activity {
        case .sketch:
            zones += Self.palette.enumerated().map { i, tint in
                bottom(i, "●", tint: tint, selected: color == i) { [unowned self] in color = i }
            }
            zones.append(bottom(5, "Undo") { [unowned self] in sketch.undo() })
            zones.append(bottom(6, "Clear") { [unowned self] in sketch.clear() })
        case .shapes:
            zones.append(bottom(0, "Clear") { [unowned self] in world.clear() })
            zones.append(bottom(1, world.gravity.rawValue) { [unowned self] in world.cycleGravity() })
            zones.append(bottom(2, "Add ball") { [unowned self] in
                world.aspect = aspect
                world.add(.sphere(center: Point(.random(in: 0.3...(aspect - 0.3)), 0.25), radius: 0.07),
                          color: NSColor(Self.palette.randomElement()!))
            })
        case .guitar:
            zones += Chord.all.enumerated().map { i, item in
                Zone(id: "chord \(item.name)", title: item.name,
                     rect: CGRect(x: 0.06 + Double(i % 2) * 0.22, y: 0.28 + Double(i / 2) * 0.2, width: 0.2, height: 0.17),
                     selected: chord.name == item.name, instant: true) { [unowned self] in chord = item }
            }
        case .drums, .theremin:
            break
        }
        return zones
    }
}
