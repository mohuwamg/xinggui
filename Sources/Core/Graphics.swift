import AppKit
import QuartzCore
import CoreText

/// The scene uses a bottom-left origin, also used by NSView and Core Graphics.
func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func paint(_ size: CGSize, scale: CGFloat, _ drawing: (CGContext) -> Void) -> CGImage {
    let context = CGContext(data: nil, width: Int(ceil(size.width * scale)),
                            height: Int(ceil(size.height * scale)), bitsPerComponent: 8,
                            bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.scaleBy(x: scale, y: scale)
    drawing(context)
    return context.makeImage()!
}

func gradient(_ colors: [CGColor], stops: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors as CFArray,
               locations: stops)!
}

func halo(_ context: CGContext, center: CGPoint, radius: CGFloat, tint: UInt32, alpha: CGFloat) {
    let glow = gradient([color(tint, alpha), color(tint, alpha * 0.27), color(tint, 0)],
                        stops: [0, 0.34, 1])
    context.drawRadialGradient(glow, startCenter: center, startRadius: 0,
                              endCenter: center, endRadius: radius, options: [])
}

func diamond(_ context: CGContext, at center: CGPoint, width: CGFloat, height: CGFloat, fill: CGColor) {
    context.setFillColor(fill)
    context.move(to: CGPoint(x: center.x - width, y: center.y))
    context.addLine(to: CGPoint(x: center.x, y: center.y + height))
    context.addLine(to: CGPoint(x: center.x + width, y: center.y))
    context.addLine(to: CGPoint(x: center.x, y: center.y - height))
    context.closePath()
    context.fillPath()
}

@discardableResult
func sprite(in parent: CALayer, size: CGSize, at center: CGPoint, image: CGImage? = nil) -> CALayer {
    let layer = CALayer()
    layer.bounds = CGRect(origin: .zero, size: size)
    layer.position = center
    layer.contents = image
    layer.minificationFilter = .trilinear
    parent.addSublayer(layer)
    return layer
}

func withoutAnimation(_ action: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    action()
    CATransaction.commit()
}

enum Artwork {
    static let twilight: CGImage? = {
        let bundle = Bundle(for: BundleMarker.self)
        guard let url = bundle.url(forResource: "Twilight", withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }()
    private final class BundleMarker: NSObject {}
}

/// Cache only the small text runs. Rotating a ring never redraws the full screen.
final class Lettering {
    static let shared = Lettering()
    static let size = CGSize(width: 94, height: 38)
    private var cache: [String: CGImage] = [:]

    func image(_ string: String, lit: Bool, year: Bool = false) -> CGImage {
        let key = (lit ? "+" : "-") + string
        if let cached = cache[key] { return cached }
        let fontSize: CGFloat = year ? 13.6 : (lit ? 16.0 : 15.2)
        let font = NSFont(name: "STSongti-SC-Black", size: fontSize)
            ?? NSFont.systemFont(ofSize: fontSize, weight: lit ? .semibold : .medium)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [
            .font: font, .kern: year ? 0.3 : 0.45,
            .foregroundColor: NSColor(cgColor: lit ? color(0xffe6a5) : color(0xf8f6ff))!
        ]))
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        let scale: CGFloat = 3
        let image = paint(Self.size, scale: scale) { c in
            let origin = CGPoint(x: Self.size.width / 2 - bounds.midX,
                                 y: Self.size.height / 2 - bounds.midY)
            c.textPosition = origin
            c.setShadow(offset: CGSize(width: 0, height: -0.7 * scale),
                        blur: 2.6 * scale, color: color(0x100a33, 0.96))
            CTLineDraw(line, c)
            if lit {
                c.setShadow(offset: .zero, blur: 4 * scale, color: color(0xffb250, 0.65))
                c.textPosition = origin
                CTLineDraw(line, c)
            }
        }
        cache[key] = image
        return image
    }
}
