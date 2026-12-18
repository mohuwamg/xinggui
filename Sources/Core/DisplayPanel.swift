import AppKit

/// The same sheet can be hosted by either the menu-bar app or ScreenSaverView.
final class DisplayPanel: NSWindow {
    private let displays: [DisplayInfo]
    private let preferences: DisplayStyles
    private var menus: [NSPopUpButton] = []
    private var pictures: [NSImageView] = []
    private var artwork: [SceneStyle: NSImage] = [:]
    private let afterSave: ((Bool) -> Void)?

    init(displays: [DisplayInfo] = DisplayInfo.connected, preferences: DisplayStyles = .shared,
         afterSave: ((Bool) -> Void)? = nil) {
        self.displays = displays
        self.preferences = preferences
        self.afterSave = afterSave
        let width: CGFloat = 606
        let rowHeight: CGFloat = 94
        let fullHeight = CGFloat(displays.count) * rowHeight
        let viewport = min(fullHeight, 4 * rowHeight)
        let height = viewport + 148
        super.init(contentRect: NSRect(x: 0, y: 0, width: width, height: height), styleMask: [.titled],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        title = "星轨 · 分屏设置"
        appearance = NSAppearance(named: .darkAqua)
        guard let body = contentView else { return }
        label("每块屏幕的画面", in: body, at: NSPoint(x: 26, y: height - 44), width: 480, size: 19, bold: true)
        label("按显示器记住选择。断开后重新接入，仍会显示上次保存的画面。",
              in: body, at: NSPoint(x: 26, y: height - 68), width: 560, secondary: true)

        let scroll = NSScrollView(frame: NSRect(x: 0, y: 66, width: width, height: viewport))
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = fullHeight > viewport
        let rows = NSView(frame: NSRect(x: 0, y: 0, width: width - 16, height: fullHeight))
        scroll.documentView = rows
        body.addSubview(scroll)

        for (index, display) in displays.enumerated() {
            let y = fullHeight - CGFloat(index + 1) * rowHeight
            let photo = NSImageView(frame: NSRect(x: 26, y: y + 11, width: 116, height: 72))
            photo.imageScaling = .scaleAxesIndependently
            photo.wantsLayer = true
            photo.layer?.cornerRadius = 8
            photo.layer?.masksToBounds = true
            rows.addSubview(photo)
            pictures.append(photo)

            let name = "\(display.position)  ·  \(display.name)"
            label(name, in: rows, at: NSPoint(x: 162, y: y + 48), width: 240, size: 14, bold: true)
            let size = "\(Int(display.frame.width)) × \(Int(display.frame.height))" + (display.scale > 1 ? "  ·  Retina" : "")
            label(size, in: rows, at: NSPoint(x: 162, y: y + 24), width: 240, secondary: true)
            let menu = NSPopUpButton(frame: NSRect(x: 413, y: y + 32, width: 165, height: 29), pullsDown: false)
            menu.addItems(withTitles: SceneStyle.allCases.map(\.title))
            menu.setAccessibilityLabel(name + "的画面")
            menu.tag = index
            menu.target = self
            menu.action = #selector(changed(_:))
            rows.addSubview(menu)
            menus.append(menu)
            select(preferences.style(for: display), row: index)
            if index > 0 {
                let line = NSBox(frame: NSRect(x: 162, y: y + rowHeight, width: 414, height: 1))
                line.boxType = .separator
                rows.addSubview(line)
            }
        }
        rows.scroll(NSPoint(x: 0, y: fullHeight - viewport))
        func button(_ text: String, x: CGFloat, w: CGFloat, action: Selector, key: String = "") {
            let button = NSButton(title: text, target: self, action: action)
            button.frame = NSRect(x: x, y: 19, width: w, height: 32)
            button.keyEquivalent = key
            body.addSubview(button)
        }
        button("推荐排列", x: 20, w: 98, action: #selector(recommend))
        let offerAll = afterSave != nil && displays.count > 1
        let right: CGFloat = offerAll ? 415 : 585
        button("取消", x: right - 164, w: 80, action: #selector(cancel), key: "\u{1b}")
        button("保存", x: right - 80, w: 80, action: #selector(saveOnly), key: offerAll ? "" : "\r")
        if offerAll {
            button("保存并启用全部屏幕", x: 419, w: 166, action: #selector(enableAll), key: "\r")
        }
    }

    private func label(_ text: String, in parent: NSView, at origin: CGPoint, width: CGFloat, size: CGFloat = 13,
                       bold: Bool = false, secondary: Bool = false) {
        let field = NSTextField(labelWithString: text)
        field.font = .systemFont(ofSize: size, weight: bold ? .semibold : .regular)
        field.textColor = secondary ? .secondaryLabelColor : .labelColor
        field.lineBreakMode = .byTruncatingTail
        field.frame = NSRect(origin: origin, size: CGSize(width: width, height: ceil(size * 1.5)))
        parent.addSubview(field)
    }

    private func select(_ style: SceneStyle, row: Int) {
        menus[row].selectItem(withTitle: style.title)
        if artwork[style] == nil, let resources = TexturePack.resources {
            let filename = style == .wheel ? "thumbnail@2x.png" : "\(style.rawValue).png"
            artwork[style] = NSImage(contentsOf: resources.appendingPathComponent(filename))
        }
        pictures[row].image = artwork[style]
    }

    @objc private func changed(_ sender: NSPopUpButton) {
        select(SceneStyle.allCases[sender.indexOfSelectedItem], row: sender.tag)
    }

    @objc private func recommend() {
        for (i, display) in displays.enumerated() { select(display.suggested, row: i) }
    }

    private func finish(_ code: NSApplication.ModalResponse) {
        if let parent = sheetParent { parent.endSheet(self, returnCode: code) }
        else { orderOut(nil) }
    }

    @objc private func cancel() { finish(.cancel) }
    @objc private func saveOnly() { commit(false) }
    @objc private func enableAll() { commit(true) }

    private func commit(_ enable: Bool) {
        var choices: [String: SceneStyle] = [:]
        for (i, display) in displays.enumerated() {
            choices[display.key] = SceneStyle.allCases[menus[i].indexOfSelectedItem]
        }
        preferences.save(choices)
        finish(.OK)
        afterSave?(enable)
    }
}
