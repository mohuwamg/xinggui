import AppKit

@main
final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let desktop = Desktop()
    private var preview: NSWindow!
    private var status: NSStatusItem!
    private var timer: Timer?
    private var desktopButton: NSButton!
    private var sleeping = false
    private var previewTarget: String?
    private var screenButton: NSPopUpButton!

    static func main() {
        let app = NSApplication.shared
        let delegate = App()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "星轨")
        status.button?.toolTip = "星轨"
        DisplayStyles.shared.rememberNewScreens(DisplayInfo.connected)
        makePreview()
        syncDisplayControls()
        updateControls()
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(sleepDisplay), name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(wakeDisplay), name: NSWorkspace.screensDidWakeNotification, object: nil)
        center.addObserver(self, selector: #selector(restartTimer), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        restartTimer()
        showPreview()
    }

    private func makePreview() {
        let visible = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        let width = min(1280, visible.width * 0.83, (visible.height - 80) * 1.46)
        let frame = NSRect(x: 0, y: 0, width: width, height: width * 0.625)
        preview = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .miniaturizable, .resizable],
                           backing: .buffered, defer: false)
        preview.isReleasedWhenClosed = false
        preview.title = "星轨"
        preview.appearance = NSAppearance(named: .darkAqua)
        preview.minSize = NSSize(width: 780, height: 455)
        preview.contentView = SceneView(frame: frame)
        preview.delegate = self
        preview.center()
        let fullscreen = NSButton(title: "全屏预览", target: self, action: #selector(toggleFullScreen))
        desktopButton = NSButton(title: "启用动态桌面", target: self, action: #selector(toggleDesktop))
        let install = NSButton(title: "安装屏保…", target: self, action: #selector(installSaver))
        screenButton = NSPopUpButton(frame: .zero, pullsDown: false)
        screenButton.widthAnchor.constraint(equalToConstant: 215).isActive = true
        screenButton.setAccessibilityLabel("预览显示器")
        screenButton.target = self
        screenButton.action = #selector(changePreview)
        let settings = NSButton(title: "分屏设置…", target: self, action: #selector(displaySettings))
        let stack = NSStackView(views: [screenButton, settings, fullscreen, desktopButton, install])
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 10)
        stack.spacing = 6
        stack.frame.size = stack.fittingSize
        let accessory = NSTitlebarAccessoryViewController()
        accessory.layoutAttribute = .right
        accessory.view = stack
        preview.addTitlebarAccessoryViewController(accessory)
    }

    private func syncDisplayControls() {
        guard let screenButton else { return }
        let displays = DisplayInfo.connected
        DisplayStyles.shared.rememberNewScreens(displays)
        let index = displays.firstIndex(where: { $0.key == previewTarget }) ?? 0
        screenButton.removeAllItems()
        for (i, display) in displays.enumerated() {
            let style = DisplayStyles.shared.style(for: display)
            screenButton.addItem(withTitle: "预览 \(i + 1) · \(display.position) · \(style.title)")
            screenButton.lastItem?.representedObject = display.key
        }
        if !displays.isEmpty { screenButton.selectItem(at: index) }
        screenButton.isHidden = displays.count < 2
        changePreview()
    }

    @objc private func changePreview() {
        previewTarget = screenButton.selectedItem?.representedObject as? String
        let match = DisplayInfo.connected.first { $0.key == previewTarget }
        (preview.contentView as? SceneView)?.show(DisplayStyles.shared.style(for: match))
    }

    @objc private func displaySettings() {
        showPreview()
        guard preview.attachedSheet == nil else { return }
        let sheet = DisplayPanel { [weak self] enable in
            guard let self else { return }
            self.syncDisplayControls()
            if enable { self.select(.all) }
            else { self.desktop.refresh() }
        }
        preview.beginSheet(sheet)
    }

    private func item(_ title: String, _ selector: Selector, _ key: String = "") -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        entry.target = self
        return entry
    }

    private func commands() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(item("打开预览", #selector(showPreview), "p"))
        menu.addItem(item("全屏预览", #selector(toggleFullScreen), "f"))
        menu.addItem(item("分屏设置…", #selector(displaySettings), ","))
        menu.addItem(.separator())
        let main = item("动态桌面 · 主显示器", #selector(mainDesktop))
        main.state = desktop.mode == .main ? .on : .off
        let all = item("动态桌面 · 所有显示器", #selector(allDesktops))
        all.state = desktop.mode == .all ? .on : .off
        menu.addItem(main)
        menu.addItem(all)
        if desktop.mode != .off { menu.addItem(item("关闭动态桌面", #selector(toggleDesktop))) }
        menu.addItem(.separator())
        menu.addItem(item("安装屏幕保护程序…", #selector(installSaver)))
        menu.addItem(item("退出星轨", #selector(quit), "q"))
        return menu
    }

    private func updateControls() {
        desktopButton.title = desktop.mode == .off ? "启用动态桌面" : "关闭动态桌面"
        status.menu = commands()
        let top = NSMenu()
        let app = NSMenuItem(title: "星轨", action: nil, keyEquivalent: "")
        app.submenu = commands()
        top.addItem(app)
        let window = NSMenuItem(title: "窗口", action: nil, keyEquivalent: "")
        let windows = NSMenu(title: "窗口")
        windows.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.submenu = windows
        top.addItem(window)
        NSApp.mainMenu = top
    }

    @objc private func showPreview() {
        NSApp.setActivationPolicy(.regular)
        if preview.isMiniaturized { preview.deminiaturize(nil) }
        preview.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func toggleFullScreen() {
        if !preview.isVisible { showPreview() }
        preview.toggleFullScreen(nil)
    }

    @objc private func mainDesktop() { select(.main) }
    @objc private func allDesktops() { select(.all) }
    @objc private func toggleDesktop() { select(desktop.mode == .off ? .main : .off) }

    private func select(_ mode: Desktop.Mode) {
        desktop.show(mode)
        updateControls()
        if mode == .off {
            showPreview()
        } else {
            preview.orderOut(nil)
            NSApp.setActivationPolicy(.accessory)
        }
    }

    @objc private func installSaver() {
        if let url = Bundle.main.url(forResource: "星轨", withExtension: "saver"),
           NSWorkspace.shared.open(url) { return }
        let alert = NSAlert()
        alert.messageText = "未能打开屏幕保护程序"
        alert.informativeText = "请在星轨的 dist 文件夹里双击「星轨.saver」，按 macOS 提示安装。"
        alert.runModal()
    }

    @objc private func restartTimer() {
        timer?.invalidate()
        guard !sleeping else { return }
        let next = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970) + 1.004)
        let timer = Timer(fireAt: next, interval: 1, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        timer.tolerance = 0.012
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        tick()
    }

    @objc private func tick() {
        if preview.isVisible && !preview.isMiniaturized && preview.occlusionState.contains(.visible) {
            (preview.contentView as? SceneView)?.tick()
        }
        for window in desktop.windows where window.occlusionState.contains(.visible) {
            (window.contentView as? SceneView)?.tick()
        }
    }

    @objc private func sleepDisplay() { sleeping = true; restartTimer() }
    @objc private func wakeDisplay() { sleeping = false; restartTimer() }
    @objc private func quit() { NSApp.terminate(nil) }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        syncDisplayControls()
        desktop.refresh()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPreview()
        return true
    }

    func windowWillClose(_ notification: Notification) {
        if desktop.mode == .off { quit() } else { NSApp.setActivationPolicy(.accessory) }
    }
}
