import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

extension Sketch {
    /// The drawing on a dark background, `height` pixels tall. Nil if there is nothing drawn.
    public func pngData(aspect: Double, height: Int, palette: [(Double, Double, Double)]) -> Data? {
        guard !strokes.isEmpty else { return nil }
        let width = Int((aspect * Double(height)).rounded())
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(red: 0.05, green: 0.05, blue: 0.09, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // Core Graphics counts y from the bottom.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        let unit = Double(height)
        for stroke in strokes {
            let (r, g, b) = palette[stroke.color % palette.count]
            let points = stroke.points.map { CGPoint(x: $0.x * unit, y: $0.y * unit) }
            for (thickness, alpha) in [(0.022, 0.3), (0.008, 1.0)] {
                context.setStrokeColor(red: r, green: g, blue: b, alpha: alpha)
                context.setLineWidth(thickness * unit)
                context.addLines(between: points.count > 1 ? points : points + points)
                context.strokePath()
            }
        }
        let data = NSMutableData()
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
