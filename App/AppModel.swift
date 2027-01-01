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
    case piano = "Air Piano"
    case pop = "Pop!"

    var isInstrument: Bool { [.guitar, .drums, .theremin, .piano].contains(self) }

    var help: String {
        switch self {
        case .sketch: "Pinch, or point with one finger, to draw. Make a fist to lift the pen. Hold an open palm to clear."
        case .shapes: "Pinch or point in empty space and draw a circle, square, triangle, line or any outline. Do the same on a solid to grab it, and open your hand to throw; add the other hand to resize and turn it. Two fingers poke, a fist bats."
        case .guitar: "Touch a chord with one hand and sweep a fingertip across the strings with the other."
        case .drums: "Strike down onto a pad with your index fingers."
        case .theremin: "Left to right sets pitch, height sets volume. Make a fist to go quiet."
        case .piano: "Tap any fingertip down onto a key, then lift to play it again."
        case .pop: "Press Start, then pop the bubbles with your fingertips. Bombs cost 5 points."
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

    var tuning = Tuning.load() {
        didSet {
            tuning.save()
            apply(tuning)
        }
    }
    var keyPresses: [String: Double] = [:] // key name -> time pressed
    var game = PopGame(aspect: 16.0 / 9, seed: UInt64.random(in: 1...UInt64.max))
    var bestScore = UserDefaults.standard.integer(forKey: "bestScore")
    var isRecording = false
    var notice: String?

    @ObservationIgnored var pianoDetector = PianoDetector()
    @ObservationIgnored var gameClock: Task<Void, Never>?
    @ObservationIgnored var noticeTimer: Task<Void, Never>?
    @ObservationIgnored let camera = Camera()
    @ObservationIgnored let audio = Audio()
    @ObservationIgnored let world = ShapesWorld()
    @ObservationIgnored var tracker = IdentityTracker()
    @ObservationIgnored var recognizers: [Int: GestureRecognizer] = [:]
    @ObservationIgnored var pens: [Int: PenControl] = [:]
    var penPoints: [Int: Point] = [:] // hands whose pen is down
    @ObservationIgnored var filters: [Int: [HandJoint: (x: OneEuroFilter, y: OneEuroFilter)]] = [:]
    @ObservationIgnored var drumDetector = DrumHitDetector()
    @ObservationIgnored var lastTips: [Int: Point] = [:]
    @ObservationIgnored var palmSince: Double?
    @ObservationIgnored var cameraHands: [TrackedHand] = []
    @ObservationIgnored var mouseHand: TrackedHand?
    @ObservationIgnored private var started = false

    func start() async {
        guard !started else { return }
        started = true
        apply(tuning)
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
                var f = bank[joint] ?? (OneEuroFilter(minCutoff: tuning.smoothing), OneEuroFilter(minCutoff: tuning.smoothing))
                hand.joints[joint] = Point(f.x.filter(p.x, at: now), f.y.filter(p.y, at: now))
                bank[joint] = f
            }
            filters[raw.id] = bank
            var recognizer = recognizers[raw.id] ?? GestureRecognizer()
            recognizer.pinchThreshold = tuning.pinch
            let gesture = recognizer.recognize(hand)
            recognizers[raw.id] = recognizer
            return TrackedHand(hand: hand, gesture: gesture)
        }
        let alive = Set(cameraHands.map(\.id))
        filters = filters.filter { alive.contains($0.key) }
        recognizers = recognizers.filter { alive.contains($0.key) }
        update(at: now, fresh: alive)
    }

    /// The pointer acts as one fingertip; holding the button is a pinch. `nil` means it left the stage.
    func mouse(_ point: Point?, down: Bool) {
        mouseHand = point.map { p in
            let joints: [HandJoint: Point] = [.indexTip: p, .thumbTip: p, .wrist: p + Point(0, 0.2), .middleMCP: p + Point(0, 0.1)]
            return TrackedHand(hand: Hand(id: Self.mouseID, joints: joints), gesture: down ? .pinch : .other)
        }
        update(at: CACurrentMediaTime(), fresh: [Self.mouseID])
    }

    // MARK: Per frame

    /// `fresh` lists the hands that actually moved, so speed-sensitive instruments ignore repeats.
    private func update(at now: Double, fresh: Set<Int>) {
        hands = cameraHands + [mouseHand].compactMap { $0 }
        updatePens(at: now)
        updateDwells(at: now)
        let alive = Set(hands.map(\.id))

        switch activity {
        case .sketch: updateSketch(at: now, alive: alive)
        case .shapes: updateShapes(at: now, alive: alive)
        case .guitar: updateGuitar(at: now)
        case .drums: updateDrums(at: now, fresh: fresh)
        case .theremin: updateTheremin()
        case .piano: updatePiano(at: now, fresh: fresh)
        case .pop: break // runs on its own clock
        }
        lastTips = Dictionary(uniqueKeysWithValues: hands.compactMap { t in t.hand.indexTip.map { (t.id, $0) } })
    }

    private func updatePens(at now: Double) {
        guard activity == .sketch || activity == .shapes else {
            pens = [:]
            penPoints = [:]
            return
        }
        let zones = zones
        var next: [Int: PenControl] = [:]
        var points: [Int: Point] = [:]
        for tracked in hands {
            // A mouse button is unambiguous, so only camera hands wait before drawing.
            var pen = pens[tracked.id] ?? PenControl(delay: tracked.id == Self.mouseID ? 0 : 0.25)
            let overControl = tracked.hand.pointerTip.map { tip in zones.contains { $0.rect.contains(CGPoint(x: tip.x, y: tip.y)) } } ?? false
            points[tracked.id] = pen.update(tracked.gesture, hand: tracked.hand, overControl: overControl, at: now)
            next[tracked.id] = pen
        }
        pens = next
        penPoints = points
    }

    private func updateDwells(at now: Double) {
        let zones = zones
        var next: [Int: DwellSelector] = [:]
        for tracked in hands where tracked.id != Self.mouseID && tracked.gesture != .pinch && tracked.gesture != .fist && penPoints[tracked.id] == nil {
            guard let tip = tracked.hand.pointerTip else { continue }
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

    func apply(_ tuning: Tuning) {
        filters = [:] // rebuilt with the new smoothing on the next frame
        drumDetector.minSpeed = tuning.drumSpeed
        drumDetector.lead = tuning.drumLead
    }

    // MARK: Controls

    var zones: [Zone] {
        let tabStep = aspect * 0.96 / Double(Activity.allCases.count)
        var zones = Activity.allCases.enumerated().map { i, item in
            Zone(id: item.rawValue, title: item.rawValue,
                 rect: CGRect(x: aspect * 0.02 + Double(i) * tabStep, y: 0.02, width: tabStep * 0.95, height: 0.085),
                 selected: activity == item) { [unowned self] in activity = item }
        }
        let toolStep = (aspect - 0.08) / 8
        func bottom(_ i: Int, _ title: String, tint: Color = .white, selected: Bool = false, _ action: @escaping () -> Void) -> Zone {
            Zone(id: "tool\(i)", title: title, rect: CGRect(x: 0.04 + Double(i) * toolStep, y: 0.88, width: toolStep * 0.9, height: 0.09),
                 tint: tint, selected: selected, action: action)
        }
        switch activity {
        case .sketch:
            zones += Self.palette.enumerated().map { i, tint in
                bottom(i, "●", tint: tint, selected: color == i) { [unowned self] in color = i }
            }
            zones.append(bottom(5, "Undo") { [unowned self] in sketch.undo() })
            zones.append(bottom(6, "Clear") { [unowned self] in sketch.clear() })
            zones.append(bottom(7, "Save") { [unowned self] in saveSketch() })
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
        case .pop:
            zones.append(bottom(0, game.isRunning ? "Stop" : "Start", tint: .green) { [unowned self] in toggleGame() })
        case .drums, .theremin, .piano:
            break
        }
        if activity.isInstrument {
            zones.append(Zone(id: "record", title: isRecording ? "■ Stop" : "● Record",
                              rect: CGRect(x: aspect - 0.3, y: 0.125, width: 0.26, height: 0.08),
                              tint: isRecording ? .white : .red, selected: isRecording) { [unowned self] in toggleRecording() })
        }
        return zones
    }
}
