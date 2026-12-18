import AppKit
import QuartzCore

private struct Seeded {
    private var state: UInt64 = 5467
    mutating func unit() -> Double {
        state = 6364136223846793005 &* state &+ 1442695040888963407
        return Double(state >> 32) / 4294967296
    }
}

final class NightSky {
    // Use the original painting's coordinates, measured from the bottom left.
    static let size = CGSize(width: 1586, height: 992)
    static let hand = CGPoint(x: 1183, y: 485)
    let layer = CALayer()
    private var stars = [(layer: CALayer, phase: Double, rate: Double)]()
    private var meteors = [CALayer]()
    private var embers = [CALayer]()
    private let palm: CALayer

    init(background: AnyObject? = nil) {
        let size = Self.size
        layer.bounds = CGRect(origin: .zero, size: size)
        layer.contents = background ?? Artwork.twilight
        layer.contentsGravity = .resize
        layer.backgroundColor = color(0x211c4b)
        if background == nil {
            sprite(in: layer, size: size, at: CGPoint(x: 793, y: 496), image: Self.starMap)
        }
        palm = sprite(in: layer, size: CGSize(width: 86, height: 86), at: Self.hand, image: Self.warm)
        var random = Seeded()
        for i in 0..<54 {
            let center = CGPoint(x: 14 + random.unit() * 1558, y: 465 + random.unit() * 520)
            let d = 8 + random.unit() * (i % 4 == 0 ? 24 : 12)
            let dot = sprite(in: layer, size: CGSize(width: d, height: d), at: center, image: Self.cold)
            stars.append((dot, random.unit() * 6.28, 0.65 + random.unit() * 1.55))
        }
        for i in 0..<3 {
            let length = [275.0, 165, 216][i]
            let meteor = sprite(in: layer, size: CGSize(width: length, height: 24),
                                at: .zero, image: Self.streak)
            meteor.anchorPoint = CGPoint(x: 0.045, y: 0.5)
            meteor.setAffineTransform(CGAffineTransform(rotationAngle: [0.54, 0.64, 0.44][i]))
            meteors.append(meteor)
        }
        for i in 0..<13 {
            let d = CGFloat(9 + i % 6 * 2)
            embers.append(sprite(in: layer, size: CGSize(width: d, height: d), at: Self.hand, image: Self.warm))
        }
    }

    func update(_ elapsed: Double) {
        for star in stars {
            star.layer.opacity = Float(0.53 + 0.45 * sin(elapsed * star.rate + star.phase))
        }
        palm.opacity = Float(0.73 + 0.23 * sin(elapsed * 1.8))
        for (i, ember) in embers.enumerated() {
            let phase = (elapsed * (0.11 + Double(i % 3) * 0.018) + Double(i) * 0.618).truncatingRemainder(dividingBy: 1)
            ember.position = Self.emberPosition(i, phase)
            ember.opacity = Float(sin(phase * .pi) * 0.88)
        }
        for (i, meteor) in meteors.enumerated() {
            let path = Self.trails[i]
            let t = (elapsed + path.offset).truncatingRemainder(dividingBy: path.period) / path.duration
            if t >= 1 {
                if !meteor.isHidden { meteor.isHidden = true }
                continue
            }
            meteor.isHidden = false
            meteor.position = path.at(t)
            meteor.opacity = Float(min(1, t * 5, (1 - t) * 3.6) * 0.9)
        }
    }

    // Use the same trajectories as the offline renderer. Running animations have
    // no delegates or completion handlers and need no application-side frame loop.
    func setCompositorRate(_ rate: Float) {
        if palm.animation(forKey: "opacity") != nil {
            for star in stars { star.layer.removeAllAnimations() }
            palm.removeAllAnimations()
            for item in embers { item.removeAllAnimations() }
            for item in meteors { item.removeAllAnimations() }
        }
        update(rate == 0 ? 2.5 : 0)
        guard rate > 0 else { return }
        let start = CACurrentMediaTime()
        func loop(_ layer: CALayer, _ key: String, _ values: [Any], seconds: Double,
                  offset: Double, times: [NSNumber]? = nil, fast: Bool = false) {
            let animation = CAKeyframeAnimation(keyPath: key)
            animation.values = values
            animation.keyTimes = times
            animation.duration = seconds
            animation.repeatCount = .infinity
            animation.beginTime = start - offset
            let maximum = fast ? rate : min(rate, 15)
            animation.preferredFrameRateRange = CAFrameRateRange(minimum: 8, maximum: maximum, preferred: maximum)
            layer.add(animation, forKey: key)
        }
        for star in stars {
            loop(star.layer, "opacity", Self.twinkle, seconds: 2 * .pi / star.rate, offset: star.phase / star.rate)
        }
        loop(palm, "opacity", Self.pulse, seconds: 2 * .pi / 1.8, offset: 0)
        for (i, ember) in embers.enumerated() {
            let duration = 1 / (0.11 + Double(i % 3) * 0.018)
            let offset = (Double(i) * 0.618).truncatingRemainder(dividingBy: 1) * duration
            loop(ember, "position", Self.emberPoints[i], seconds: duration, offset: offset)
            loop(ember, "opacity", Self.fade, seconds: duration, offset: offset)
        }
        for (i, meteor) in meteors.enumerated() {
            let path = Self.trails[i]
            let end = path.duration / path.period
            meteor.isHidden = false
            loop(meteor, "position", [NSValue(point: path.start), NSValue(point: path.at(1)), NSValue(point: path.at(1))],
                 seconds: path.period, offset: path.offset, times: [0, NSNumber(value: end), 1], fast: true)
            loop(meteor, "opacity", [0.0, 0.9, 0.9, 0.0, 0.0], seconds: path.period, offset: path.offset,
                 times: [0, NSNumber(value: end / 5), NSNumber(value: end * (1 - 1 / 3.6)), NSNumber(value: end), 1])
        }
    }

    // Immutable samples are identical across displays. Box them once, not on each resume.
    private static let twinkle = (0...16).map { NSNumber(value: 0.53 + 0.45 * sin(Double($0) * .pi / 8)) }
    private static let pulse = (0...16).map { NSNumber(value: 0.73 + 0.23 * sin(Double($0) * .pi / 8)) }
    private static let fade = (0...16).map { NSNumber(value: sin(Double($0) * .pi / 16) * 0.88) }
    private static let emberPoints = (0..<13).map { index in
        (0...16).map { NSValue(point: emberPosition(index, Double($0) / 16)) }
    }

    private static func emberPosition(_ i: Int, _ phase: Double) -> CGPoint {
        let angle = Double(i) * 2.4 + phase * 2.5
        let travel = 15 + 110 * phase
        return CGPoint(x: hand.x + cos(angle) * travel - 28 * phase,
                       y: hand.y + sin(angle) * travel * 0.38 + 65 * phase)
    }

    private struct Trail {
        let period, offset, duration, length, slope: Double
        let start: CGPoint

        func at(_ t: Double) -> CGPoint {
            CGPoint(x: start.x - t * length, y: start.y - t * length * slope)
        }
    }

    private static let trails = [
        Trail(period: 11.6, offset: 0.68, duration: 1.9, length: 750, slope: 0.6, start: CGPoint(x: 1050, y: 1020)),
        Trail(period: 14.3, offset: 10.6, duration: 1.35, length: 410, slope: 0.745, start: CGPoint(x: 1645, y: 908)),
        Trail(period: 18.4, offset: 11.2, duration: 1.65, length: 610, slope: 0.47, start: CGPoint(x: 462, y: 965))
    ]

    private static let cold = spark(0xb3cbff)
    private static let warm = spark(0xffb351)

    private static func spark(_ tint: UInt32) -> CGImage {
        paint(CGSize(width: 40, height: 40), scale: 2) { c in
            let center = CGPoint(x: 20, y: 20)
            halo(c, center: center, radius: 20, tint: tint, alpha: 0.8)
            diamond(c, at: center, width: 13, height: 1, fill: color(0xffffff, 0.78))
            diamond(c, at: center, width: 1.4, height: 15, fill: color(0xffffff, 0.83))
            c.setFillColor(color(0xfffaff))
            c.fillEllipse(in: CGRect(x: 17.5, y: 17.5, width: 5, height: 5))
        }
    }

    private static let streak = paint(CGSize(width: 276, height: 24), scale: 2) { c in
        halo(c, center: CGPoint(x: 12, y: 12), radius: 12, tint: 0x92c3ff, alpha: 0.72)
        c.setFillColor(color(0xe0f0ff))
        c.fillEllipse(in: CGRect(x: 10.3, y: 10.3, width: 3.4, height: 3.4))
        c.move(to: CGPoint(x: 12, y: 10.95))
        c.addLine(to: CGPoint(x: 276, y: 12))
        c.addLine(to: CGPoint(x: 12, y: 13.05))
        c.clip()
        let tail = gradient([color(0xf5fbff), color(0x94bcff, 0.54), color(0xbcc9ff, 0)], stops: [0, 0.38, 1])
        c.drawLinearGradient(tail, start: CGPoint(x: 12, y: 12), end: CGPoint(x: 276, y: 12), options: [])
    }

    static let starMap: CGImage = paint(NightSky.size, scale: 1.5) { c in
        var random = Seeded()
        for _ in 0..<1580 {
            let x = random.unit() * 1586
            let y = 320 + sqrt(random.unit()) * 672
            let radius = 0.25 + pow(random.unit(), 5) * 1.35
            let alpha = min(1, (y - 320) / 340) * (0.16 + random.unit() * 0.73)
            c.setFillColor(color(0xd9e6ff, alpha))
            c.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
        }
        let groups: [[(CGFloat, CGFloat)]] = [
            [(20,775), (65,827), (89,810), (125,859), (156,832), (148,789), (89,810)],
            [(1113,862), (1163,854), (1195,810), (1241,807), (1277,751), (1313,774), (1295,827), (1241,807)],
            [(1370,657), (1403,705), (1446,675), (1515,729), (1564,692)],
            [(75,546), (114,577), (94,635), (54,628), (75,546), (59,500)],
            [(814,946), (863,906), (872,926), (911,892), (945,908)]
        ]
        for points in groups {
            let path = points.map { CGPoint(x: $0.0, y: $0.1) }
            c.addLines(between: path)
            c.setLineWidth(0.85)
            c.setStrokeColor(color(0x9db7ff, 0.30))
            c.strokePath()
            for p in path {
                halo(c, center: p, radius: 8, tint: 0x9aaeff, alpha: 0.57)
                c.setFillColor(color(0xddeaff, 0.9))
                c.fillEllipse(in: CGRect(x: p.x - 1.7, y: p.y - 1.7, width: 3.4, height: 3.4))
            }
        }
    }
}
