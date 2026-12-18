import ScreenSaver
import AppKit

/// Cache only value types. Never retain an NSScreen, a window, or textures across runs.
/// Styles are queried independently so a preference change is visible at the next start.
@MainActor
private final class ScreenMap {
    static let shared = ScreenMap()
    private var snapshot: [DisplayInfo]?

    private init() {
        NotificationCenter.default.addObserver(self, selector: #selector(invalidate),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    @objc private func invalidate() { snapshot = nil }

    var displays: [DisplayInfo] {
        if let snapshot { return snapshot }
        let current = DisplayInfo.scan(includeNames: false)
        if !current.isEmpty {
            snapshot = current
            DisplayStyles.shared.rememberNewScreens(current)
        }
        return current
    }
}

/// One wall-clock tick per second, shared by all screens in this host process.
/// A weak client list ensures the timer never owns a saver view.
@MainActor
private final class WallClock {
    static let shared = WallClock()
    private let clients = NSHashTable<XingGuiSaverView>.weakObjects()
    private var timer: Timer?

    func add(_ view: XingGuiSaverView) {
        clients.add(view)
        guard timer == nil else { return }
        let first = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970) + 1.004)
        let timer = Timer(fireAt: first, interval: 1, target: self, selector: #selector(fire),
                          userInfo: nil, repeats: true)
        timer.tolerance = 0.012
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func remove(_ view: XingGuiSaverView) {
        clients.remove(view)
        if clients.allObjects.isEmpty { stop() }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
    }

    @objc private func fire() {
        let live = clients.allObjects
        guard !live.isEmpty else { stop(); return }
        let time = LocalTick(Date())
        for view in live { view.update(time) }
    }
}

@objc(XingGuiSaverView)
final class XingGuiSaverView: ScreenSaverView {
    private var options: DisplayPanel?
    private var presentedSize: CGSize = .zero
    private var displayID: CGDirectDisplayID?
    private var scene: Scene?
    private var running = false
    private var reduced = false
    private var frameRate: Float = 30
    private var attached = false
    private let host = CALayer()

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        // Keep ScreenSaverView's required lifecycle and a slow resync callback.
        // WallClock aligns the visible clock to whole seconds, independently of entry time.
        animationTimeInterval = 60
        host.backgroundColor = color(0x10122d)
        layer = host
        wantsLayer = true
        if isPreview, let url = Bundle(for: Self.self).url(forResource: "thumbnail@2x", withExtension: "png"),
           let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
            host.contentsGravity = .resizeAspectFill
            host.contents = CGImageSourceCreateImageAtIndex(source, 0, nil)
        }
    }

    required init?(coder: NSCoder) { nil }

    override var hasConfigureSheet: Bool { true }

    override var configureSheet: NSWindow? {
        if let options, options.isVisible { return options }
        let panel = DisplayPanel()
        options = panel
        return panel
    }

    private func desiredStyle() -> SceneStyle {
        let displays = ScreenMap.shared.displays
        let target = DisplayInfo.resolve(in: displays, screenID: displayID,
                                         size: bounds.size, preview: isPreview)
        return DisplayStyles.shared.style(for: target)
    }

    @objc private func screenChanged() {
        guard running, scene != nil else { return }
        displayID = window?.screen.map(DisplayInfo.id)
        let style = desiredStyle()
        guard style != scene?.style else { return }
        install(style)
    }

    private func install(_ style: SceneStyle) {
        withoutAnimation {
            let active = Scene(pack: TexturePack.bundled(small: isPreview), style: style)
            scene?.root.removeFromSuperlayer()
            scene = active
            host.contents = nil
            host.addSublayer(active.root)
            presentedSize = bounds.size
            active.layout(size: bounds.size)
            animateOneFrame()
            // The star field runs entirely in the compositor.
            if style == .sky { WallClock.shared.remove(self) }
            else { WallClock.shared.add(self) }
        }
    }

    override func layout() {
        super.layout()
        guard presentedSize != bounds.size, scene != nil else { return }
        screenChanged()
        if presentedSize != bounds.size {
            presentedSize = bounds.size
            scene?.layout(size: presentedSize)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NotificationCenter.default
        center.removeObserver(self, name: NSWindow.willCloseNotification, object: nil)
        center.removeObserver(self, name: NSWindow.didChangeScreenNotification, object: nil)
        if let window {
            attached = true
            center.addObserver(self, selector: #selector(screenChanged), name: NSWindow.didChangeScreenNotification, object: window)
            screenChanged()
            NotificationCenter.default.addObserver(self, selector: #selector(windowClosing),
                                                   name: NSWindow.willCloseNotification, object: window)
        } else if attached {
            attached = false
            stopAnimation()
        }
    }

    @objc private func windowClosing() { stopAnimation() }

    override func startAnimation() {
        guard !running else { return }
        running = true
        super.startAnimation()
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged),
                                               name: DisplayStyles.changed, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(powerOrMotionChanged),
                                               name: .NSProcessInfoPowerStateDidChange, object: nil)
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(powerOrMotionChanged),
                           name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(suspendScene), name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(resumeScene), name: NSWorkspace.screensDidWakeNotification, object: nil)
        resumeScene()
    }

    @objc private func resumeScene() {
        guard running, scene == nil else { return }
        displayID = window?.screen.map(DisplayInfo.id)
        install(desiredStyle())
    }

    fileprivate func update(_ time: LocalTick) {
        guard running, let scene else { return }
        scene.tickSaver(time: time, fps: frameRate, reducedMotion: reduced)
    }

    @objc private func powerOrMotionChanged() { animateOneFrame() }

    override func animateOneFrame() {
        guard running, scene != nil else { return }
        // Refresh on entry, settings notifications and the host's minute resync.
        reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        frameRate = isPreview ? 12 : (ProcessInfo.processInfo.isLowPowerModeEnabled ? 15 : 30)
        update(LocalTick(Date()))
    }

    @objc private func suspendScene() {
        WallClock.shared.remove(self)
        withoutAnimation {
            scene?.root.removeFromSuperlayer()
            scene = nil
        }
    }

    override func stopAnimation() {
        guard running else { return }
        running = false
        super.stopAnimation()
        NotificationCenter.default.removeObserver(self, name: DisplayStyles.changed, object: nil)
        NotificationCenter.default.removeObserver(self, name: .NSProcessInfoPowerStateDidChange, object: nil)
        options = nil
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        suspendScene()
    }
}
