import AppKit
import CoreText
import QuartzCore

/// One split flap for each pair. The two faces rotate about the same horizontal axle.
/// The model tree always shows the final time, even if the compositor skips a frame.
final class DigitalClock {
    let layer = CALayer()
    private let cards: [Card]
    private var lastSecond: Int?
    private var wasAnimating = false
    private var motion: Motion?
    static let duration = 0.42

    private static let outlines = makeDigits()

    init() {
        let paths = Self.outlines
        cards = ["hours", "minutes", "seconds"].map { Card(name: $0, digits: paths) }
        layer.name = "flipClock"
        for card in cards { layer.addSublayer(card.layer) }
    }

    func layout(in area: CGRect) {
        let vertical = area.height > area.width * 1.12
        let size = vertical ? CGSize(width: 320, height: 898) : CGSize(width: 1000, height: 286)
        let scale = min(area.width * 0.9 / size.width, area.height * (vertical ? 0.9 : 0.76) / size.height)
        layer.bounds = CGRect(origin: .zero, size: size)
        layer.position = CGPoint(x: area.midX, y: area.midY)
        layer.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
        for (index, card) in cards.enumerated() {
            let offset = CGFloat(index - 1)
            card.layer.position = CGPoint(x: size.width / 2 + (vertical ? 0 : offset * 340),
                                          y: size.height / 2 - (vertical ? offset * 306 : 0))
        }
    }

    func update(_ tick: LocalTick, fps: Float?) {
        let consecutive = lastSecond == tick.second - 1
        if wasAnimating && (fps == nil || (lastSecond != tick.second && !consecutive)) {
            for card in cards { card.cancel() }
        }
        wasAnimating = fps != nil
        guard lastSecond != tick.second else { return }
        lastSecond = tick.second
        if let fps, consecutive, motion?.fps != fps { motion = Motion(fps: fps) }
        let flip = fps != nil && consecutive ? motion : nil
        cards[0].set(tick.hour, motion: flip)
        cards[1].set(tick.minute, motion: flip)
        cards[2].set(tick.secondOfMinute, motion: flip)
    }

    /// Normalize one typeface to tabular, condensed numerals. No text layout during a flip.
    private static func makeDigits() -> [CGPath] {
        let font = (NSFont(name: "HelveticaNeue-Bold", size: 280) ??
            NSFont.monospacedDigitSystemFont(ofSize: 280, weight: .bold)) as CTFont
        let shapes = (0...9).map { n -> CGPath in
            var character = UniChar(48 + n)
            var glyph: CGGlyph = 0
            CTFontGetGlyphsForCharacters(font, &character, &glyph, 1)
            return CTFontCreatePathForGlyph(font, glyph, nil)!
        }
        let zero = shapes[0].boundingBoxOfPath
        let sx = 121 / zero.width, sy = 210 / zero.height
        return shapes.map { outline in
            var transform = CGAffineTransform(a: sx, b: 0, c: 0, d: sy,
                                              tx: -outline.boundingBoxOfPath.midX * sx, ty: -zero.midY * sy)
            return outline.copy(using: &transform)!
        }
    }

    private final class Half {
        let plate = CAGradientLayer()
        let shade = CALayer()
        private let pair = [CAShapeLayer(), CAShapeLayer()]

        init(upper: Bool) {
            // AppKit's unflipped coordinates place the upper flap above the pivot.
            let pivot: CGFloat = upper ? 0 : 143
            plate.bounds = CGRect(x: 0, y: 0, width: 320, height: 143)
            plate.anchorPoint = CGPoint(x: 0.5, y: upper ? 0 : 1)
            plate.position = CGPoint(x: 160, y: 143)
            plate.cornerRadius = 21
            plate.maskedCorners = upper ? [.layerMinXMaxYCorner, .layerMaxXMaxYCorner] : [.layerMinXMinYCorner, .layerMaxXMinYCorner]
            plate.masksToBounds = true
            plate.startPoint = CGPoint(x: 0.5, y: 1)
            plate.endPoint = CGPoint(x: 0.5, y: 0)
            plate.colors = upper ? [color(0x3b3b3d), color(0x222224), color(0x1b1b1d), color(0x161618)]
                                 : [color(0x303032), color(0x262628), color(0x202022), color(0x19191b)]
            plate.locations = [0, 0.008, 0.94, 1]
            for (i, digit) in pair.enumerated() {
                digit.position = CGPoint(x: i == 0 ? 94 : 226, y: pivot)
                digit.fillColor = color(upper ? 0xdcdcdc : 0xf3f3f3)
                plate.addSublayer(digit)
            }
            shade.frame = plate.bounds
            shade.backgroundColor = color(0x000000)
            shade.opacity = 0
            plate.addSublayer(shade)
        }

        func set(_ number: Int, paths: [CGPath]) {
            pair[0].path = paths[number / 10]
            pair[1].path = paths[number % 10]
        }

        func cancel() {
            plate.removeAllAnimations()
            shade.removeAllAnimations()
        }
    }

    private final class Card {
        let layer = CALayer()
        private let digits: [CGPath]
        private let top = Half(upper: true), bottom = Half(upper: false)
        private let oldTop = Half(upper: true), oldBottom = Half(upper: false)
        private var value: Int?

        init(name: String, digits: [CGPath]) {
            self.digits = digits
            layer.name = name
            layer.bounds = CGRect(x: 0, y: 0, width: 320, height: 286)
            oldTop.plate.opacity = 0
            oldBottom.plate.opacity = 0
            for half in [top, oldBottom, oldTop, bottom] { layer.addSublayer(half.plate) }

            let seam = CALayer()
            seam.frame = CGRect(x: 0, y: 141.6, width: 320, height: 2.8)
            seam.backgroundColor = color(0x000000)
            layer.addSublayer(seam)
            for x: CGFloat in [6, 306] {
                let pin = CAGradientLayer()
                pin.frame = CGRect(x: x, y: 131, width: 8, height: 24)
                pin.cornerRadius = 3
                pin.borderWidth = 1.5
                pin.borderColor = color(0x030303)
                pin.colors = [color(0x0c0c0d), color(0x515154), color(0x161617)]
                layer.addSublayer(pin)
            }
        }

        func cancel() {
            top.cancel()
            bottom.cancel()
            oldTop.cancel()
            oldBottom.cancel()
        }

        func set(_ number: Int, motion: Motion?) {
            guard number != value else { return }
            let previous = value
            value = number
            top.set(number, paths: digits)
            bottom.set(number, paths: digits)
            guard let motion, let previous else { return }
            oldTop.set(previous, paths: digits)
            oldBottom.set(previous, paths: digits)

            // Gravity accelerates the leaf through the midpoint. The reverse face
            // lands on the lower stop, rebounds slightly, then rests.
            func apply(_ animation: CAKeyframeAnimation, to target: CALayer) {
                target.add(animation, forKey: animation.keyPath)
            }
            apply(motion.fall, to: oldTop.plate)
            apply(motion.land, to: bottom.plate)
            apply(motion.hideFront, to: oldTop.plate)
            apply(motion.holdPrevious, to: oldBottom.plate)
            apply(motion.showBack, to: bottom.plate)
            apply(motion.reveal, to: top.shade)
            apply(motion.darken, to: oldTop.shade)
            apply(motion.lighten, to: bottom.shade)
            apply(motion.shadow, to: oldBottom.shade)
        }

    }

    // All cards share one set of templates at the current power-dependent frame rate.
    // CALayer makes its own copy at add(_:forKey:).
    private final class Motion {
        let fps: Float
        init(fps: Float) { self.fps = fps }
        private func frames(_ key: String, _ times: [NSNumber], _ values: [Any]) -> CAKeyframeAnimation {
            let animation = CAKeyframeAnimation(keyPath: key)
            animation.duration = DigitalClock.duration
            animation.preferredFrameRateRange = CAFrameRateRange(minimum: min(10, fps), maximum: fps, preferred: fps)
            animation.keyTimes = times
            animation.values = values
            return animation
        }

        private func rotation(_ degrees: CGFloat) -> NSValue {
            var camera = CATransform3DIdentity
            camera.m34 = -1 / 2620
            let angle = degrees * .pi / 180
            return NSValue(caTransform3D: CATransform3DRotate(camera, angle, 1, 0, 0))
        }

        lazy var fall = frames("transform", [0, 0.12, 0.24, 0.36, 0.46, 0.54, 1],
                                         [0, 4, 17, 39, 65, 90, 90].map(rotation))
        lazy var land = frames("transform", [0, 0.54, 0.64, 0.74, 0.82, 0.9, 1],
                                         [-90, -90, -57, -24, 0, -5, 0].map(rotation))
        lazy var hideFront = frames("opacity", [0, 0.539, 0.54, 1], [1, 1, 0, 0])
        lazy var showBack = frames("opacity", [0, 0.54, 0.541, 1], [0, 0, 1, 1])
        lazy var holdPrevious = frames("opacity", [0, 0.97, 1], [1, 1, 0])
        lazy var reveal = frames("opacity", [0, 0.35, 0.58, 1], [0.55, 0.19, 0, 0])
        lazy var darken = frames("opacity", [0, 0.23, 0.54, 1], [0, 0.07, 0.66, 0.66])
        lazy var lighten = frames("opacity", [0, 0.54, 0.74, 0.82, 1], [0.6, 0.6, 0.12, 0, 0])
        lazy var shadow = frames("opacity", [0, 0.48, 0.83, 1], [0, 0, 0.66, 0.66])
    }
}
