import AppKit

/// Non-interactive windows at desktop level. No system wallpaper is overwritten.
final class Desktop {
    enum Mode { case off, main, all }
    private(set) var mode: Mode = .off
    private(set) var windows: [NSWindow] = []

    func show(_ mode: Mode) {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        self.mode = mode
        guard mode != .off else { return }
        let screens = NSScreen.screens
        let displays = DisplayInfo.connected
        DisplayStyles.shared.rememberNewScreens(displays)
        for screen in screens.prefix(mode == .main ? 1 : screens.count) {
            let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.setFrame(screen.frame, display: false)
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            window.ignoresMouseEvents = true
            window.hasShadow = false
            window.isOpaque = true
            window.isReleasedWhenClosed = false
            window.isExcludedFromWindowsMenu = true
            window.animationBehavior = .none
            let frame = screen.frame
            let visible = screen.visibleFrame
            let info = displays.first { $0.displayID == DisplayInfo.id(screen) }
            let canvas = SceneView(frame: NSRect(origin: .zero, size: frame.size),
                                   style: DisplayStyles.shared.style(for: info))
            canvas.areas = NSEdgeInsets(top: frame.maxY - visible.maxY, left: visible.minX - frame.minX,
                                       bottom: visible.minY - frame.minY, right: frame.maxX - visible.maxX)
            window.contentView = canvas
            window.orderFrontRegardless()
            windows.append(window)
        }
    }

    func refresh() {
        if mode != .off { show(mode) }
    }
}
