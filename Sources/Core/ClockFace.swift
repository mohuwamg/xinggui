import AppKit
import QuartzCore

/// Layout is independent of time and display size. Keep only immutable geometry
/// between sessions, never layers, screens or pixel buffers.
private struct RingLayout {
    struct Glyph {
        let normal, bright: CGPoint
        let rect, highlight: CGRect
        let angle: CGFloat
    }
    let ranges: [Range<Int>]
    let glyphs: [Glyph]

    private static let fixed = Dial.allCases.map { RingLayout($0, days: 31) }
    static func layout(for dial: Dial, days: Int) -> RingLayout {
        if dial == .day && days != 31 { return RingLayout(.day, days: days) }
        return fixed[dial.rawValue]
    }

    private init(_ dial: Dial, days: Int) {
        let labels = dial.labels(days: days)
        let radius = ClockFace.radii[dial.rawValue]
        var items: [Glyph] = []
        var spans: [Range<Int>] = []
        for (i, text) in labels.enumerated() {
            let angle = -CGFloat(i) * 2 * .pi / CGFloat(labels.count)
            let x = cos(angle), y = sin(angle)
            let start = items.count
            let middle = CGFloat(text.count - 1) / 2
            for (j, char) in text.enumerated() {
                let slot = TexturePack.indices[char]!
                func point(_ pitch: CGFloat) -> CGPoint {
                    let r = radius + (CGFloat(j) - middle) * pitch
                    return CGPoint(x: 500 + r * x, y: 500 + r * y)
                }
                items.append(Glyph(normal: point(15.65), bright: point(16.45), rect: WheelTextures.rect(slot),
                                   highlight: WheelTextures.rect(slot + TexturePack.glyphs.count), angle: angle))
            }
            spans.append(start..<items.count)
        }
        ranges = spans
        glyphs = items
    }
}

private final class Ring {
    let container: CALayer
    private let dial: Dial
    private let pack: WheelTextures?
    private var layout: RingLayout?
    private var labels = [String]()
    private var sprites = [CALayer]()
    private var selected: Int?
    private var moving = false
    private var count: Int { layout?.ranges.count ?? labels.count }

    init(_ dial: Dial, parent: CALayer, pack: WheelTextures?) {
        self.dial = dial
        self.pack = pack
        container = sprite(in: parent, size: parent.bounds.size, at: CGPoint(x: 500, y: 500))
    }

    private func label(_ index: Int, lit: Bool) {
        if let layout {
            for i in layout.ranges[index] {
                let glyph = layout.glyphs[i]
                sprites[i].position = lit ? glyph.bright : glyph.normal
                sprites[i].contentsRect = lit ? glyph.highlight : glyph.rect
            }
        } else {
            sprites[index].contents = Lettering.shared.image(labels[index], lit: lit)
        }
    }

    private func build(days: Int) {
        if let pack {
            let geometry = RingLayout.layout(for: dial, days: days)
            layout = geometry
            // Place the glyphs directly on the ring. One batched insertion and no
            // temporary word containers or per-letter string layout on subsequent ticks.
            sprites = geometry.glyphs.map { glyph in
                let item = CALayer()
                item.bounds = CGRect(origin: .zero, size: TexturePack.cell)
                item.position = glyph.normal
                item.contents = pack.letters
                item.contentsRect = glyph.rect
                item.setAffineTransform(CGAffineTransform(rotationAngle: glyph.angle))
                return item
            }
            container.sublayers = sprites
        } else {
            container.sublayers = nil
            labels = dial.labels(days: days)
            let radius = ClockFace.radii[dial.rawValue]
            sprites = labels.indices.map { index in
                let angle = -CGFloat(index) * 2 * .pi / CGFloat(labels.count)
                let p = CGPoint(x: 500 + radius * cos(angle), y: 500 + radius * sin(angle))
                let item = sprite(in: container, size: Lettering.size, at: p)
                item.contents = Lettering.shared.image(labels[index], lit: false)
                item.setAffineTransform(CGAffineTransform(rotationAngle: angle))
                return item
            }
        }
    }

    func select(_ newIndex: Int, days: Int = 31, adjacent: Bool, compositorFPS: Float?) {
        let previous = selected
        let rebuild = count == 0 || (dial == .day && count != days)
        guard rebuild || previous != newIndex else { return }
        if rebuild { build(days: days) }
        else if let previous { label(previous, lit: false) }
        label(newIndex, lit: true)
        // At wrap-around take one step through zero, never a full revolution.
        moving = adjacent && previous.map { ($0 + 1) % count == newIndex || (rebuild && newIndex == 0) } == true
        selected = newIndex
        if let fps = compositorFPS {
            rotate(remaining: 0)
            if moving {
                let step = 2 * CGFloat.pi / CGFloat(count)
                let animation = CABasicAnimation(keyPath: "transform.rotation.z")
                animation.fromValue = CGFloat(newIndex - 1) * step
                animation.toValue = CGFloat(newIndex) * step
                animation.duration = 0.44
                animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0.1, 0.36, 1)
                animation.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: fps, preferred: fps)
                container.add(animation, forKey: "step")
            } else { container.removeAnimation(forKey: "step") }
            moving = false
        } else {
            rotate(remaining: moving ? 1 : 0)
        }
    }

    private func rotate(remaining: CGFloat) {
        guard let selected else { return }
        let angle = (CGFloat(selected) - remaining) * 2 * .pi / CGFloat(count)
        container.setAffineTransform(CGAffineTransform(rotationAngle: angle))
    }

    func advance(fraction: Double, reducedMotion: Bool) {
        guard moving else { return }
        let t = reducedMotion ? 1 : min(1, fraction / 0.44)
        rotate(remaining: (1 - t) * (1 - t) * (1 - t) * (1 + 3 * t))
        moving = t < 1
    }
}

final class ClockFace {
    static let radii: [CGFloat] = [63, 127, 201, 274, 355, 439]
    let layer = CALayer()
    private let year: CALayer
    private let pack: WheelTextures?
    private var rings = [Ring]()
    private var lastYear: String?
    private var day: Int?
    private var previousTick: LocalTick?

    init(pack source: TexturePack? = nil) {
        let pack = source?.wheel()
        self.pack = pack
        let size = CGSize(width: 1000, height: 1000)
        let center = CGPoint(x: 500, y: 500)
        layer.bounds = CGRect(origin: .zero, size: size)
        let plate = sprite(in: layer, size: size, at: center)
        if let pack { pack.installPlate(on: plate) }
        else { plate.contents = Self.ornament }
        year = sprite(in: layer, size: Lettering.size, at: center)
        for dial in Dial.allCases {
            rings.append(Ring(dial, parent: layer, pack: pack))
        }
    }

    private func displayYear(_ text: String) {
        guard let pack else {
            year.contents = Lettering.shared.image(text, lit: true, year: true)
            return
        }
        pack.displayYear(text, on: year)
    }

    func update(_ date: Date, reducedMotion: Bool, compositorFPS: Float? = nil) {
        update(LocalTick(date), reducedMotion: reducedMotion, compositorFPS: compositorFPS)
    }

    func update(_ tick: LocalTick, reducedMotion: Bool, compositorFPS: Float?) {
        let second = tick.second
        let previous = previousTick
        let adjacent = !reducedMotion && previous?.second == second - 1
        if day != tick.startOfLocalDay {
            day = tick.startOfLocalDay
            let now = ClockTime(tick.date)
            if now.year != lastYear {
                displayYear(now.year)
                lastYear = now.year
            }
            for dial in [Dial.month, .day, .weekday] {
                rings[dial.rawValue].select(now[dial], days: now.days, adjacent: adjacent, compositorFPS: compositorFPS)
            }
        }
        if previous?.hour != tick.hour {
            rings[Dial.hour.rawValue].select(tick.hour, adjacent: adjacent, compositorFPS: compositorFPS)
        }
        if previous?.minute != tick.minute {
            rings[Dial.minute.rawValue].select(tick.minute, adjacent: adjacent, compositorFPS: compositorFPS)
        }
        if previous?.secondOfMinute != tick.secondOfMinute {
            rings[Dial.second.rawValue].select(tick.secondOfMinute, adjacent: adjacent, compositorFPS: compositorFPS)
        }
        previousTick = tick
        guard compositorFPS == nil else { return }
        for ring in rings { ring.advance(fraction: tick.date.timeIntervalSince1970 - Double(second), reducedMotion: reducedMotion) }
    }

    static let ornament: CGImage = paint(CGSize(width: 1000, height: 1000), scale: 2) { c in
        c.translateBy(x: 500, y: 500)
        drawRim(c)
        drawAxis(c)
    }

    static func drawRim(_ c: CGContext) {
        let shadow = gradient([color(0x141134, 0.08), color(0x150e36, 0.16), color(0x160f39, 0)],
                              stops: [0, 0.82, 1])
        c.drawRadialGradient(shadow, startCenter: .zero, startRadius: 0,
                             endCenter: .zero, endRadius: 499, options: [])
        // Fine divisions, deliberately lighter than the type.
        for (radius, opacity) in [(90.0, 0.15), (164.0, 0.22), (314.0, 0.16), (396.0, 0.16), (480.0, 0.26)] {
            c.setLineWidth(0.64)
            c.setStrokeColor(color(0xe4dcff, opacity))
            c.strokeEllipse(in: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2))
        }
        for index in 0..<240 {
            c.saveGState()
            c.rotate(by: CGFloat(index) * .pi / 120)
            let major = index % 20 == 0
            let medium = index % 4 == 0
            c.setStrokeColor(color(major ? 0xffe7af : 0xe2e6ff, major ? 0.9 : (medium ? 0.59 : 0.34)))
            c.setLineWidth(major ? 1.1 : 0.7)
            c.move(to: CGPoint(x: 480, y: 0))
            c.addLine(to: CGPoint(x: major ? 490 : (medium ? 486 : 483), y: 0))
            c.strokePath()
            if major {
                diamond(c, at: CGPoint(x: 480, y: 0), width: 4.2, height: 2, fill: color(0xffe4af, 0.9))
            }
            if medium {
                c.setFillColor(color(0xf9f4ff, 0.54))
                c.fillEllipse(in: CGRect(x: 395, y: -1, width: 2, height: 2))
            }
            c.restoreGState()
        }

    }

    static func drawAxis(_ c: CGContext) {
        c.saveGState()
        c.clip(to: CGRect(x: -48, y: -16, width: 543, height: 32))
        let band = gradient([color(0x281739, 0), color(0x241437, 0.56), color(0x281739, 0)],
                            stops: [0, 0.50, 1])
        c.drawLinearGradient(band, start: CGPoint(x: 0, y: -16), end: CGPoint(x: 0, y: 16), options: [])
        c.restoreGState()
        for y in [-13.0, 13.0] {
            c.setStrokeColor(color(0xffda95, 0.47))
            c.setLineWidth(0.68)
            c.move(to: CGPoint(x: -31, y: y))
            c.addLine(to: CGPoint(x: 465, y: y))
            c.strokePath()
        }
        for x in [38.0, 90.0, 164.0, 234.0, 314.0, 396.0, 480.0] {
            diamond(c, at: CGPoint(x: x, y: 0), width: 1.45, height: 2.65, fill: color(0xffdd97))
        }
        for y in [-20.0, 20.0] {
            diamond(c, at: CGPoint(x: 0, y: y), width: 2, height: 4.8, fill: color(0xffdf9b))
            diamond(c, at: CGPoint(x: 0, y: y), width: 5, height: 1, fill: color(0xffdf9b))
        }
    }
}
