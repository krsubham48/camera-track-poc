// Draws the app icon into App/Assets.xcassets. Run from the project root: swift Tools/make_icon.swift
import AppKit

func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func gradient(_ colors: [CGColor]) -> CGGradient { CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)! }

// Designed on a 1024 canvas with the origin bottom-left.
func draw(_ c: CGContext) {
    // macOS icon grid: an 824 rounded square centred on the canvas, with a soft shadow.
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.35))
    c.addPath(tile)
    c.setFillColor(color(0x1b1446))
    c.fillPath()
    c.restoreGState()

    c.addPath(tile)
    c.clip()
    c.drawLinearGradient(gradient([color(0x3b1d8f), color(0x171241), color(0x07071a)]),
                         start: CGPoint(x: 200, y: 924), end: CGPoint(x: 824, y: 100), options: [])
    c.drawRadialGradient(gradient([color(0x22d3ee, 0.28), color(0x22d3ee, 0)]),
                         startCenter: CGPoint(x: 420, y: 420), startRadius: 0,
                         endCenter: CGPoint(x: 420, y: 420), endRadius: 380, options: [])

    // The air stroke, sweeping out of the index fingertip.
    let tip = CGPoint(x: 424, y: 748)
    let stroke = CGMutablePath()
    stroke.move(to: tip)
    stroke.addCurve(to: CGPoint(x: 704, y: 708), control1: CGPoint(x: 486, y: 868), control2: CGPoint(x: 658, y: 856))
    stroke.addCurve(to: CGPoint(x: 850, y: 668), control1: CGPoint(x: 744, y: 604), control2: CGPoint(x: 812, y: 602))
    c.setLineCap(.round)
    for (width, alpha) in [(CGFloat(76), CGFloat(0.16)), (50, 0.28)] {
        c.addPath(stroke)
        c.setStrokeColor(color(0xf472b6, alpha))
        c.setLineWidth(width)
        c.strokePath()
    }
    c.saveGState()
    c.addPath(stroke.copy(strokingWithWidth: 28, lineCap: .round, lineJoin: .round, miterLimit: 10))
    c.clip()
    c.drawLinearGradient(gradient([color(0xfde047), color(0xf472b6), color(0xc084fc)]),
                         start: tip, end: CGPoint(x: 850, y: 668), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    c.restoreGState()

    // The tracked hand: wrist, then four joints per finger.
    let wrist = CGPoint(x: 462, y: 196)
    let fingers: [[(CGFloat, CGFloat)]] = [
        [(370, 252), (300, 326), (258, 408), (226, 480)], // thumb
        [(392, 436), (398, 554), (410, 654), (424, 748)], // index
        [(486, 444), (516, 556), (538, 648), (556, 726)], // middle
        [(566, 418), (614, 504), (646, 578), (670, 644)], // ring
        [(628, 362), (688, 418), (730, 470), (762, 520)], // little
    ]
    let chains = fingers.map { $0.map { CGPoint(x: $0.0, y: $0.1) } }

    c.move(to: wrist)
    chains.forEach { c.addLine(to: $0[0]) }
    c.closePath()
    c.setFillColor(color(0x22d3ee, 0.16))
    c.fillPath()

    c.setLineJoin(.round)
    c.setLineWidth(24)
    c.setStrokeColor(color(0x67e8f9, 0.9))
    for chain in chains {
        c.addLines(between: [wrist] + chain)
    }
    c.addLines(between: chains.dropFirst().map { $0[0] })
    c.strokePath()

    func dot(_ p: CGPoint, _ radius: CGFloat, _ fill: CGColor) {
        c.setFillColor(fill)
        c.fillEllipse(in: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
    }
    dot(wrist, 30, color(0xffffff))
    for chain in chains {
        chain.dropLast().forEach { dot($0, 20, color(0xffffff)) }
        dot(chain[3], 28, color(0xa5f3fc))
    }
    // The drawing fingertip glows.
    c.drawRadialGradient(gradient([color(0xfde047, 0.85), color(0xfde047, 0)]),
                         startCenter: tip, startRadius: 0, endCenter: tip, endRadius: 100, options: [])
    dot(tip, 38, color(0xfef08a))
    dot(tip, 18, color(0xffffff))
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
        draw(c)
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
