import AppKit
import CoreGraphics

@main
struct Icon {
    static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        for side in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let pixels = side * scale
                let icon = paint(CGSize(width: 1024, height: 1024), scale: CGFloat(pixels) / 1024) { c in
                    let frame = CGRect(x: 92, y: 92, width: 840, height: 840)
                    let path = CGPath(roundedRect: frame, cornerWidth: 192, cornerHeight: 192, transform: nil)
                    c.addPath(path)
                    c.clip()
                    let background = gradient([color(0x0a1239), color(0x3c347d), color(0xd05977), color(0xffac66)],
                                              stops: [0, 0.46, 0.84, 1])
                    c.drawLinearGradient(background, start: CGPoint(x: 512, y: 932),
                                         end: CGPoint(x: 512, y: 92), options: [])
                    c.translateBy(x: 512, y: 512)
                    halo(c, center: .zero, radius: 310, tint: 0xaa9afa, alpha: 0.72)
                    c.setLineCap(.round)
                    for radius in [298.0, 241.0] {
                        if pixels < 64 && radius == 241 { continue }
                        c.setLineWidth(radius == 298 ? (pixels < 64 ? 38 : 16) : 3.4)
                        c.setStrokeColor(color(0xfff3d1, radius == 298 ? 0.98 : 0.72))
                        c.addArc(center: .zero, radius: radius, startAngle: 0.97, endAngle: 6.63, clockwise: false)
                        c.strokePath()
                    }
                    if pixels >= 64 {
                        for i in 0..<60 {
                            if (4...9).contains(i) { continue }
                            c.saveGState()
                            c.rotate(by: CGFloat(i) * .pi / 30)
                            c.setStrokeColor(color(0xffeed8, 0.87))
                            c.setLineWidth(i % 5 == 0 ? 9 : 4)
                            c.move(to: CGPoint(x: 268, y: 0))
                            c.addLine(to: CGPoint(x: i % 5 == 0 ? 239 : 257, y: 0))
                            c.strokePath()
                            c.restoreGState()
                        }
                    }
                    c.setLineWidth(pixels < 64 ? 38 : 23)
                    c.move(to: CGPoint(x: -102, y: 112))
                    c.addLine(to: .zero)
                    c.addLine(to: CGPoint(x: 227, y: 184))
                    c.setStrokeColor(color(0xffefc6))
                    c.strokePath()
                    c.setFillColor(color(0xfff3d5))
                    c.fillEllipse(in: CGRect(x: -31, y: -31, width: 62, height: 62))
                    let p = CGPoint(x: 232, y: 186)
                    halo(c, center: p, radius: 185, tint: 0xffb964, alpha: 0.98)
                    diamond(c, at: p, width: 42, height: 155, fill: color(0xffefb8))
                    diamond(c, at: p, width: 128, height: 38, fill: color(0xfff3c8))
                    diamond(c, at: CGPoint(x: -158, y: 38), width: 24, height: 36, fill: color(0xfffbf1))
                    diamond(c, at: CGPoint(x: 38, y: -140), width: 17, height: 25, fill: color(0xffe6af))
                }
                let name = "icon_\(side)x\(side)" + (scale == 2 ? "@2x" : "") + ".png"
                try NSBitmapImageRep(cgImage: icon).representation(using: .png, properties: [:])!
                    .write(to: folder.appendingPathComponent(name))
            }
        }
    }
}
