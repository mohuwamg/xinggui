import AppKit

@main
struct DisplayTests {
    static func main() {
        _ = NSApplication.shared
        let suite = "local.xinggui.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = DisplayStyles(defaults: defaults)
        let sizes = [CGSize(width: 2056, height: 1329), CGSize(width: 2560, height: 1440),
                     CGSize(width: 2560, height: 1600)]
        let list = sizes.indices.map { i in
            DisplayInfo(key: "screen-\(i)", name: "Test", frame: CGRect(origin: .zero, size: sizes[i]),
                        scale: 1, position: String(i), suggested: SceneStyle.allCases[i], displayID: UInt32(i + 1))
        }
        preferences.rememberNewScreens(list)
        precondition(list.map { preferences.style(for: $0) } == SceneStyle.allCases)
        precondition(DisplayInfo.resolve(in: list, screenID: 1, size: sizes[1], preview: false)?.key == list[1].key)
        precondition(DisplayInfo.resolve(in: list, screenID: 3, size: .zero, preview: true)?.key == list[0].key)
        let twin = DisplayInfo(key: "twin", name: "Test", frame: list[1].frame, scale: 1,
                               position: "any", suggested: .wheel, displayID: 4)
        precondition(DisplayInfo.resolve(in: list + [twin], screenID: 4, size: sizes[1], preview: false)?.key == "twin")
        // Use a disposable preferences suite so tests never change any personal selections.
        let panel = DisplayPanel(displays: list, preferences: preferences)
        func nested(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(nested) }
        let views = nested(panel.contentView!)
        let menus = views.compactMap { $0 as? NSPopUpButton }.sorted { $0.tag < $1.tag }
        precondition(menus.count == 3)
        let labels = views.compactMap { $0 as? NSButton }
        menus[1].selectItem(withTitle: SceneStyle.sky.title)
        menus[2].selectItem(withTitle: SceneStyle.digital.title)
        labels.first { $0.title == "保存" }!.performClick(nil)
        let loaded = DisplayStyles(defaults: UserDefaults(suiteName: suite)!)
        loaded.rememberNewScreens([list[2],list[0]])
        precondition(loaded.style(for: list[1]) == .sky && loaded.style(for: list[2]) == .digital)
        let scene = SceneView(frame: NSRect(x: 0, y: 0, width: 800, height: 500), style: .digital)
        for style in [SceneStyle.digital, .sky, .wheel, .sky] {
            scene.show(style)
            precondition(scene.scene.root.name == style.rawValue && scene.layer?.sublayers?.count == 1)
            precondition(scene.scene.root.sublayers!.count == (style == .wheel ? 3 : 1))
        }
        testFlipClock()
        print("✓ 分屏设置保存、断开重连、相同分辨率、窗口迁移、预览切换")
    }
    static func testFlipClock() {
        func shouldNotLoad() -> TexturePack? { fatalError("Flip clock tried to load sky textures") }
        let scene = Scene(pack: shouldNotLoad(), style: .digital)
        let face = scene.root.sublayers!.first!
        precondition(face.name == "flipClock" && scene.root.backgroundColor == color(0))
        let cards = face.sublayers!
        precondition(cards.map(\.name) == ["hours", "minutes", "seconds"])
        for (width, height) in [(320, 200), (2560, 1440), (1080, 1920), (3456, 900)] {
            scene.layout(size: CGSize(width: width, height: height),
                         safeArea: NSEdgeInsets(top: 30, left: 0, bottom: 60, right: 0))
            precondition(face.frame.minY >= 60 && face.frame.maxY <= CGFloat(height - 30))
            precondition(face.frame.minX >= 0 && face.frame.maxX <= CGFloat(width))
            precondition(cards.allSatisfy { face.bounds.contains($0.frame) })
            precondition((cards[0].position.y > cards[2].position.y) == (height > width))
        }
        let cal = Calendar(identifier: .gregorian)
        let start = cal.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 23, minute: 58, second: 58))!
        func tick(_ t: Double, reduced: Bool = false) {
            scene.tickSaver(date: start.addingTimeInterval(t), fps: 15, reducedMotion: reduced)
        }
        func moving() -> [Bool] {
            cards.map { $0.sublayers!.contains { $0.animation(forKey: "transform") != nil } }
        }
        func digit(_ card: CALayer, _ i: Int, top: Bool) -> CGPath {
            let plate = card.sublayers![top ? 0 : 3]
            return (plate.sublayers![i] as! CAShapeLayer).path!
        }
        let still = [false, false, false]
        tick(0)
        precondition(moving() == still)
        tick(1)
        precondition(moving() == [false, false, true])
        tick(2)
        precondition(moving() == [false, true, true])
        tick(61) // A delayed tick after sleep must snap to the correct time.
        precondition(moving() == still)
        tick(62)
        precondition(moving() == [true, true, true])
        let zero = digit(cards[0], 0, top: true)
        for card in cards {
            for i in 0...1 {
                precondition(digit(card, i, top: true) == zero && digit(card, i, top: false) == zero)
            }
        }
        tick(62.1, reduced: true)
        precondition(moving() == still)
        tick(63, reduced: true)
        precondition(moving() == still && digit(cards[2], 1, top: true) != zero)
        tick(-1)
        precondition(moving() == still)
        print("✓ 黑底翻牌、横竖屏、整分与跨年进位、校时、减少动态效果、跳过星空图集")
    }
}
