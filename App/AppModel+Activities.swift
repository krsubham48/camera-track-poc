import AppKit
import HandCore
import QuartzCore

/// What each activity does with the hands on every frame.
extension AppModel {
    func updateSketch(at now: Double, alive: Set<Int>) {
        for tracked in hands {
            let point = penPoints[tracked.id]
            sketch.pen(hand: tracked.id, at: point ?? .zero, down: point != nil, color: color)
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

    func updateShapes(at now: Double, alive: Set<Int>) {
        world.aspect = aspect
        for tracked in hands {
            let id = tracked.id
            if let point = penPoints[id] {
                if world.isHolding(id) {
                    world.move(hand: id, to: point, handSize: tracked.hand.size, time: now)
                } else if shapeDrafts[id] != nil {
                    shapeDrafts[id]?.append(point)
                } else if !world.grab(hand: id, at: point, handSize: tracked.hand.size, time: now),
                          !world.join(hand: id, at: point) {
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
            case .twoFingers: [tracked.hand[.indexTip], tracked.hand[.middleTip]].compactMap { $0.map { ($0, 0.025) } }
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

    func updateGuitar(at now: Double) {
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

    func updateDrums(at now: Double, fresh: Set<Int>) {
        let pads = pads
        for tracked in hands where fresh.contains(tracked.id) {
            guard let tip = tracked.hand.indexTip else { continue }
            if let hit = drumDetector.update(key: tracked.id, tip: tip, time: now, pads: pads) {
                audio.drum(hit.sound, strength: hit.strength)
                flashes.append(Flash(sound: hit.sound, time: now))
            }
        }
        flashes.removeAll { now - $0.time > 0.25 }
    }

    var keyboard: PianoKeyboard {
        PianoKeyboard(minX: aspect * 0.04, maxX: aspect * 0.96, top: 0.55, bottom: 0.88)
    }

    func updatePiano(at now: Double, fresh: Set<Int>) {
        let keyboard = keyboard
        for tracked in hands where fresh.contains(tracked.id) {
            // The pointer is a single finger; its stand-in thumb would double every note.
            let fingers = tracked.id == Self.mouseID ? [Finger.index] : Finger.allCases
            for (i, finger) in fingers.enumerated() {
                guard let tip = tracked.hand[finger.joints[3]] else { continue }
                if let key = pianoDetector.update(finger: tracked.id * 10 + i, tip: tip, time: now, keyboard: keyboard) {
                    audio.key(key.frequency)
                    keyPresses[key.name] = now
                }
            }
        }
    }

    func updateTheremin() {
        let theremin = Theremin(width: aspect)
        audio.sustain(hands.compactMap { tracked in
            let silent = tracked.gesture == .fist || (tracked.id == Self.mouseID && tracked.gesture != .pinch)
            return silent ? nil : tracked.hand.indexTip.map { theremin.tone(at: $0) }
        })
    }

    // MARK: Pop game

    func toggleGame() {
        gameClock?.cancel()
        if game.isRunning {
            game.stop()
            return
        }
        game.aspect = aspect
        game.start(at: CACurrentMediaTime())
        // Its own clock, so bubbles keep rising even when no hands are in view.
        gameClock = Task { [weak self] in
            while !Task.isCancelled, let self, self.game.isRunning {
                self.tickGame(at: CACurrentMediaTime())
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    private func tickGame(at now: Double) {
        let tips = hands.flatMap { tracked in Finger.allCases.compactMap { tracked.hand[$0.joints[3]] } }
        for bubble in game.update(at: now, tips: tips) {
            if bubble.isBomb {
                audio.drum(.kick, strength: 1)
            } else {
                audio.key(523.25 * pow(2, Double(game.score % 8) / 12))
            }
        }
        if game.score > bestScore && !game.isRunning {
            bestScore = game.score
            UserDefaults.standard.set(bestScore, forKey: "bestScore")
        }
    }

    // MARK: Saving

    func saveSketch() {
        let palette = Self.palette.map { color -> (Double, Double, Double) in
            let c = NSColor(color).usingColorSpace(.sRGB) ?? .white
            return (c.redComponent, c.greenComponent, c.blueComponent)
        }
        guard let data = sketch.pngData(aspect: aspect, height: 1440, palette: palette) else {
            show("Nothing to save yet. Draw something first.")
            return
        }
        do {
            let url = try Library.newFile(in: .picturesDirectory, name: "Sketch", extension: "png")
            try data.write(to: url)
            show("Saved \(url.lastPathComponent) to Pictures/CameraTrack")
        } catch {
            show("Could not save: \(error.localizedDescription)")
        }
    }

    func toggleRecording() {
        if isRecording {
            stopRecording()
            return
        }
        do {
            try audio.startRecording(to: Library.newFile(in: .musicDirectory, name: "Take", extension: "m4a"))
            isRecording = true
            show("Recording what you play…")
        } catch {
            show("Could not record: \(error.localizedDescription)")
        }
    }

    func stopRecording() {
        guard let url = audio.stopRecording() else { return }
        isRecording = false
        show("Saved \(url.lastPathComponent) to Music/CameraTrack")
    }

    func show(_ message: String) {
        notice = message
        noticeTimer?.cancel()
        noticeTimer = Task {
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { notice = nil }
        }
    }

    func leave(_ old: Activity) {
        audio.sustain([])
        for id in world.holders { world.release(hand: id) }
        shapeDrafts = [:]
        pens = [:]
        penPoints = [:]
        for tracked in hands { sketch.pen(hand: tracked.id, at: .zero, down: false, color: color) }
        palmSince = nil
        if game.isRunning { toggleGame() }
        // Only instruments have a Stop button.
        if isRecording && !activity.isInstrument { stopRecording() }
    }
}
