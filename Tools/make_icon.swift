// Draws the app icon into App/Assets.xcassets. Run from the project root: swift Tools/make_icon.swift
import AppKit

func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func gradient(_ colors: [CGColor]) -> CGGradient { CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)! }

// Designed on a 1024 canvas with the origin bottom-left. `scale` is pixels per canvas unit,
// needed because Core Graphics measures shadows in pixels.
func draw(_ c: CGContext, scale: CGFloat) {
    // macOS icon grid: an 824 rounded square centred on the canvas, with a soft shadow.
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -12 * scale), blur: 28 * scale, color: color(0x000000, 0.35))
    c.addPath(tile)
    c.setFillColor(color(0x14123a))
    c.fillPath()
    c.restoreGState()

    c.addPath(tile)
    c.clip()
    c.drawLinearGradient(gradient([color(0x23233f), color(0x121226)]),
                         start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    func halo(_ center: CGPoint, _ radius: CGFloat, _ hex: Int, _ alpha: CGFloat) {
        c.drawRadialGradient(gradient([color(hex, alpha), color(hex, alpha * 0.35), color(hex, 0)]),
                             startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }

    // A ribbon along two joined cubic curves, hair-thin at the tail and full at the head.
    func bezier(_ p: [CGPoint], _ t: CGFloat) -> CGPoint {
        let u = 1 - t, w = [u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t]
        return CGPoint(x: zip(p, w).reduce(0) { $0 + $1.0.x * $1.1 }, y: zip(p, w).reduce(0) { $0 + $1.0.y * $1.1 })
    }
    func ribbon(_ first: [CGPoint], _ second: [CGPoint], width: CGFloat) -> CGPath {
        let steps = 240
        let spine = (0...steps).map { i -> CGPoint in
            let t = CGFloat(i) / CGFloat(steps) * 2
            return t <= 1 ? bezier(first, t) : bezier(second, t - 1)
        }
        var left: [CGPoint] = [], right: [CGPoint] = []
        for i in 0...steps {
            let a = spine[max(i - 1, 0)], b = spine[min(i + 1, steps)]
            let length = max(hypot(b.x - a.x, b.y - a.y), 0.001)
            let t = CGFloat(i) / CGFloat(steps)
            let half = width / 2 * pow(t, 1.1)
            let n = CGPoint(x: -(b.y - a.y) / length * half, y: (b.x - a.x) / length * half)
            left.append(CGPoint(x: spine[i].x + n.x, y: spine[i].y + n.y))
            right.append(CGPoint(x: spine[i].x - n.x, y: spine[i].y - n.y))
        }
        let path = CGMutablePath()
        path.addLines(between: left + right.reversed())
        path.closeSubpath()
        // Round the head.
        let head = spine[steps]
        path.addEllipse(in: CGRect(x: head.x - width / 2, y: head.y - width / 2, width: width, height: width))
        return path
    }
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    func glowing(_ path: CGPath, colors: [CGColor], glow: CGColor, blurs: [CGFloat]) {
        for blur in blurs {
            c.saveGState()
            c.setShadow(offset: .zero, blur: blur * scale, color: glow)
            c.addPath(path)
            c.setFillColor(glow)
            c.fillPath(using: .winding)
            c.restoreGState()
        }
        c.saveGState()
        c.addPath(path)
        c.clip(using: .winding)
        c.drawLinearGradient(gradient(colors), start: point(240, 340), end: point(700, 660),
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.restoreGState()
    }

    let head = point(700, 660)
    let swoosh = ribbon([point(244, 372), point(352, 268), point(466, 318), point(500, 480)],
                        [point(500, 480), point(532, 632), point(604, 696), head], width: 40)
    glowing(swoosh, colors: [color(0x8b93c9), color(0xc7bfe8), color(0xf6f1ff)],
            glow: color(0xb4a7e8, 0.35), blurs: [56, 20])

    // Four-pointed sparkles with pinched sides.
    func sparkle(_ at: CGPoint, _ r: CGFloat, _ tint: Int = 0xffffff, alpha: CGFloat = 1) {
        halo(at, r * 1.7, tint, 0.28 * alpha)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: at.x, y: at.y + r))
        for (dx, dy) in [(CGFloat(1), CGFloat(0)), (0, -1), (-1, 0), (0, 1)] {
            path.addQuadCurve(to: CGPoint(x: at.x + dx * r, y: at.y + dy * r), control: CGPoint(x: at.x, y: at.y))
        }
        c.saveGState()
        c.setShadow(offset: .zero, blur: r * 0.35 * scale, color: color(tint, alpha))
        c.addPath(path)
        c.setFillColor(color(0xffffff, alpha))
        c.fillPath()
        c.restoreGState()
    }
    sparkle(head, 76, 0xe9e2ff)
}

let folder = URL(fileURLWithPath: "App/Assets.xcassets/AppIcon.appiconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        draw(c, scale: CGFloat(pixels) / 1024)
        let name = "icon_\(points)@\(scale)x.png"
        let png = NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
        try png.write(to: folder.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}

let info = ["author": "xcode", "version": 1] as [String: Any]
func json(_ object: [String: Any], to url: URL) throws {
    try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]).write(to: url)
}
try json(["images": images, "info": info], to: folder.appendingPathComponent("Contents.json"))
try json(["info": info], to: folder.deletingLastPathComponent().appendingPathComponent("Contents.json"))
