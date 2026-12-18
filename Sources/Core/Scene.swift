import AppKit
import QuartzCore

struct Composition {
    let imageFrame: CGRect
    let palm: CGPoint
    let center: CGPoint
    let scale: CGFloat
    let beam: CGRect

    init(size: CGSize, safeArea: NSEdgeInsets = NSEdgeInsets()) {
        let w = size.width, h = size.height
        let image = NightSky.size
        let zoom = max(w / image.width, h / image.height)
        let fullWidth = image.width * zoom, fullHeight = image.height * zoom
        // When cropping a narrow display keep the character in the right third.
        let dx = min(0, max(w - fullWidth, w * 0.748 - NightSky.hand.x * zoom))
        let dy = max((h - fullHeight) / 2, -fullHeight * 0.085)
        imageFrame = CGRect(x: dx, y: dy, width: fullWidth, height: fullHeight)
        palm = CGPoint(x: dx + NightSky.hand.x * zoom, y: dy + NightSky.hand.y * zoom)

        let usable = CGRect(x: safeArea.left, y: safeArea.bottom,
                            width: max(1, w - safeArea.left - safeArea.right),
                            height: max(1, h - safeArea.top - safeArea.bottom))
        let portrait = w / h < 1.0
        let diameter = min(usable.height * 0.937, usable.width * (portrait ? 0.89 : 0.66))
        scale = diameter / 1000
        let x = portrait ? usable.midX : usable.minX + min(usable.width * 0.419, usable.width * 0.725 - diameter / 2)
        let preferredY = portrait ? h * 0.756 : palm.y
        let y = max(usable.minY + diameter / 2, min(usable.maxY - diameter / 2, preferredY))
        center = CGPoint(x: x, y: y)
        let start = x + 488 * scale
        beam = CGRect(x: start, y: y - scale * 0.55, width: portrait || abs(y - palm.y) > 20 * scale
                      ? 0 : max(0, palm.x - start - 9 * scale), height: scale * 1.1)
    }
}

final class Scene {
    let root = CALayer()
    private let sky: NightSky?
    let style: SceneStyle
    private let pack: TexturePack?
    private let clock: ClockFace?
    private let digital: DigitalClock?
    private var frameLimit: Float?
    private let beam = CAGradientLayer()
    private var still = false

    init(pack loadPack: @autoclosure () -> TexturePack? = nil, style: SceneStyle = .wheel) {
        self.style = style
        // Black flip clocks do not allocate the sky, particle layers or texture atlas.
        let pack = style == .digital ? nil : loadPack()
        self.pack = pack
        sky = style == .digital ? nil : NightSky(background: pack?.horizon)
        clock = style == .wheel ? ClockFace(pack: pack) : nil
        digital = style == .digital ? DigitalClock() : nil
        root.name = style.rawValue
        root.masksToBounds = true
        root.backgroundColor = color(style == .digital ? 0x000000 : 0x11132f)
        if let sky { root.addSublayer(sky.layer) }
        if let digital { root.addSublayer(digital.layer) }
        guard let clock else { return }
        root.addSublayer(clock.layer)
        beam.colors = [color(0xffdd91, 0.62), color(0xffd99c, 0.21), color(0xffe7ba, 0.93)]
        beam.startPoint = CGPoint(x: 0, y: 0.5)
        beam.endPoint = CGPoint(x: 1, y: 0.5)
        root.addSublayer(beam)
    }

    func layout(size: CGSize, safeArea: NSEdgeInsets = NSEdgeInsets()) {
        guard size.width > 0, size.height > 0 else { return }
        withoutAnimation {
            root.frame = CGRect(origin: .zero, size: size)
            if let digital {
                digital.layout(in: CGRect(x: safeArea.left, y: safeArea.bottom,
                    width: max(1, size.width - safeArea.left - safeArea.right),
                    height: max(1, size.height - safeArea.top - safeArea.bottom)))
                return
            }
            guard let sky else { return }
            let layout = Composition(size: size, safeArea: safeArea)
            let factor = layout.imageFrame.width / NightSky.size.width
            sky.layer.position = CGPoint(x: layout.imageFrame.midX, y: layout.imageFrame.midY)
            sky.layer.setAffineTransform(CGAffineTransform(scaleX: factor, y: factor))
            if let clock {
                clock.layer.position = layout.center
                clock.layer.setAffineTransform(CGAffineTransform(scaleX: layout.scale, y: layout.scale))
                beam.frame = layout.beam
            }
        }
    }

    /// Screen savers update only the calendar on the CPU. Core Animation interpolates between ticks.
    func tickSaver(date: Date, fps: Float, reducedMotion: Bool) {
        tickSaver(time: LocalTick(date), fps: fps, reducedMotion: reducedMotion)
    }

    func tickSaver(time: LocalTick, fps: Float, reducedMotion: Bool) {
        withoutAnimation {
            let limit = reducedMotion ? 0 : fps
            if frameLimit != limit {
                sky?.setCompositorRate(limit)
                frameLimit = limit
            }
            digital?.update(time, fps: reducedMotion ? nil : fps)
            clock?.update(time, reducedMotion: reducedMotion, compositorFPS: fps)
        }
    }

    func update(date: Date, elapsed: Double, reducedMotion: Bool = false) {
        withoutAnimation {
            digital?.update(LocalTick(date), fps: nil)
            clock?.update(date, reducedMotion: reducedMotion)
            if !reducedMotion || !still {
                sky?.update(reducedMotion ? 2.5 : elapsed)
            }
            still = reducedMotion
        }
    }
}

final class SceneView: NSView {
    private(set) var scene: Scene
    var areas = NSEdgeInsets() { didSet { needsLayout = true } }

    init(frame: CGRect, style: SceneStyle = .wheel) {
        scene = Scene(pack: TexturePack.bundled(small: false), style: style)
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(scene.root)
        scene.layout(size: frame.size)
        tick()
    }

    func show(_ style: SceneStyle) {
        guard scene.style != style else { return }
        withoutAnimation {
            scene.root.removeFromSuperlayer()
            scene = Scene(pack: TexturePack.bundled(small: false), style: style)
            layer?.addSublayer(scene.root)
            scene.layout(size: bounds.size, safeArea: areas)
            tick()
        }
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        scene.layout(size: bounds.size, safeArea: areas)
    }

    func tick() {
        scene.tickSaver(date: Date(), fps: ProcessInfo.processInfo.isLowPowerModeEnabled ? 15 : 30,
                        reducedMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }
}
