import HandCore
import QuartzCore
import SwiftUI

/// Everything an activity draws over the video.
struct ActivityCanvas: View {
    let model: AppModel

    var body: some View {
        TimelineView(.animation(paused: !model.activity.isInstrument)) { _ in
            Canvas { context, size in
                let scale = size.height
                let now = CACurrentMediaTime()
                func at(_ p: Point) -> CGPoint { CGPoint(x: p.x * scale, y: p.y * scale) }
                func line(_ points: [Point], _ color: Color, _ width: Double) {
                    var path = Path()
                    path.addLines(points.map(at))
                    context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                }

                switch model.activity {
                case .sketch:
                    for stroke in model.sketch.strokes {
                        let color = AppModel.palette[stroke.color]
                        line(stroke.points, color.opacity(0.3), 16)
                        line(stroke.points, color, 6)
                    }
                case .shapes:
                    for draft in model.shapeDrafts.values { line(draft, .white, 4) }
                case .guitar:
                    let strings = model.strings
                    for (i, y) in strings.ys.enumerated() {
                        let age = now - (model.vibration[i] ?? -10)
                        let swing = age < 1.5 ? 0.012 * exp(-age * 3) * sin(age * 90) : 0
                        var path = Path()
                        path.move(to: at(Point(strings.minX, y)))
                        path.addQuadCurve(to: at(Point(strings.maxX, y)), control: at(Point((strings.minX + strings.maxX) / 2, y + swing * 2)))
                        let muted = model.chord.frequencies[i] == nil
                        context.stroke(path, with: .color(muted ? .gray.opacity(0.4) : .orange), lineWidth: 5 - Double(i) * 0.6)
                    }
                case .drums:
                    for pad in model.pads {
                        let hit = model.flashes.contains { $0.sound == pad.sound && now - $0.time < 0.15 }
                        let r = pad.radius * scale * (hit ? 1.08 : 1), c = at(pad.center)
                        let oval = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * 0.6, width: r * 2, height: r * 1.2))
                        context.fill(oval, with: .color(.orange.opacity(hit ? 0.85 : 0.3)))
                        context.stroke(oval, with: .color(.white), lineWidth: 3)
                        context.draw(Text(pad.sound.rawValue.capitalized).font(.title3.bold()).foregroundStyle(.white), at: c)
                    }
                case .theremin:
                    for i in 0...8 {
                        let x = model.aspect * Double(i) / 8
                        line([Point(x, 0.14), Point(x, 1)], .white.opacity(0.15), 1)
                    }
                    let theremin = Theremin(width: model.aspect)
                    for tracked in model.hands where tracked.gesture != .fist {
                        guard let tip = tracked.hand.indexTip else { continue }
                        let tone = theremin.tone(at: tip)
                        let r = scale * (0.03 + tone.amplitude * 0.2)
                        let c = at(tip)
                        context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(.purple.opacity(0.45)))
                        context.draw(Text("\(Int(tone.frequency)) Hz").font(.headline).foregroundStyle(.white), at: CGPoint(x: c.x, y: c.y - r - 12))
                    }
                case .piano:
                    let keyboard = model.keyboard
                    // White keys first, so the black ones sit on top.
                    for key in keyboard.keys.sorted(by: { !$0.isBlack && $1.isBlack }) {
                        let pressed = now - (model.keyPresses[key.name] ?? -10) < 0.2
                        let height = (keyboard.bottom - keyboard.top) * (key.isBlack ? 0.6 : 1)
                        let rect = CGRect(x: key.minX * scale, y: keyboard.top * scale, width: (key.maxX - key.minX) * scale, height: height * scale)
                        let shape = Path(roundedRect: rect, cornerRadius: 6)
                        context.fill(shape, with: .color(pressed ? .cyan : key.isBlack ? .black.opacity(0.85) : .white.opacity(0.7)))
                        context.stroke(shape, with: .color(.black), lineWidth: 2)
                        if !key.isBlack {
                            context.draw(Text(key.name).font(.callout.bold()).foregroundStyle(.black), at: CGPoint(x: rect.midX, y: rect.maxY - 16))
                        }
                    }
                case .pop:
                    for bubble in model.game.bubbles {
                        let r = bubble.radius * scale, c = at(bubble.position)
                        let circle = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                        context.fill(circle, with: .color(bubble.isBomb ? .black.opacity(0.8) : .cyan.opacity(0.35)))
                        context.stroke(circle, with: .color(bubble.isBomb ? .red : .white), lineWidth: 3)
                        if bubble.isBomb {
                            context.draw(Text("💣").font(.system(size: r)), at: c)
                        }
                    }
                    let status = model.game.isRunning ? "Score \(model.game.score)   ·   \(Int(model.game.timeLeft.rounded(.up)))s"
                        : "Score \(model.game.score)   ·   Best \(model.bestScore)"
                    context.draw(Text(status).font(.system(size: scale * 0.05, weight: .bold, design: .rounded)).foregroundStyle(.white),
                                 at: at(Point(model.aspect / 2, 0.17)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
