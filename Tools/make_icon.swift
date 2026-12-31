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
    c.setFillColor(color(0x15141f))
    c.fillPath()
    c.restoreGState()

    c.addPath(tile)
    c.clip()
    c.drawLinearGradient(gradient([color(0x1c1b29), color(0x0f0e17)]),
                         start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

    // One soft point of light: the fingertip, seen in the dark.
    let centre = CGPoint(x: 512, y: 512)
    c.drawRadialGradient(gradient([color(0xffd9a8, 0.95), color(0xf29e8e, 0.45), color(0x8d7bd6, 0.14), color(0x8d7bd6, 0)]),
                         startCenter: centre, startRadius: 0, endCenter: centre, endRadius: 330, options: [])
    c.setFillColor(color(0xfff6ea))
    c.fillEllipse(in: CGRect(x: centre.x - 62, y: centre.y - 62, width: 124, height: 124))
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
