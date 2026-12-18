import AppKit
import ScreenSaver

enum SceneStyle: String, CaseIterable {
    case wheel, digital, sky

    var title: String {
        switch self {
        case .wheel: return "中文轮盘"
        case .digital: return "翻页时钟"
        case .sky: return "纯动态星空"
        }
    }
}

/// Only presentation order depends on the desktop arrangement. Preferences use the hardware UUID.
struct DisplayInfo {
    let key: String
    let name: String
    let frame: CGRect
    let scale: CGFloat
    let position: String
    let suggested: SceneStyle
    let displayID: CGDirectDisplayID

    static func id(_ screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    static var connected: [DisplayInfo] { scan(includeNames: true) }

    static func scan(includeNames: Bool) -> [DisplayInfo] {
        let screens = NSScreen.screens
        guard let main = screens.first else { return [] }
        let others = screens.dropFirst().sorted {
            if $0.frame.midX != $1.frame.midX { return $0.frame.midX < $1.frame.midX }
            return $0.frame.midY > $1.frame.midY
        }
        var seen = Set<String>()
        return ([main] + others).enumerated().map { index, screen in
            let displayID = id(screen)
            var key = "id-\(displayID)"
            if let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() {
                key = CFUUIDCreateString(nil, uuid) as String
            }
            if !seen.insert(key).inserted { key += "-\(displayID)" }
            let dx = screen.frame.midX - main.frame.midX
            let dy = screen.frame.midY - main.frame.midY
            let position = index == 0 ? "主显示器" :
                abs(dx) >= abs(dy) ? (dx < 0 ? "左侧" : "右侧") : (dy < 0 ? "下方" : "上方")
            var name = ""
            if includeNames {
                let rawName = screen.localizedName.trimmingCharacters(in: .whitespacesAndNewlines)
                name = CGDisplayIsBuiltin(displayID) != 0 ? "内建显示器" :
                    (rawName.isEmpty ? "外接显示器" : rawName)
            }
            return DisplayInfo(key: key, name: name, frame: screen.frame, scale: screen.backingScaleFactor,
                               position: position, suggested: SceneStyle.allCases[index % SceneStyle.allCases.count],
                               displayID: displayID)
        }
    }

    /// Some screen saver hosts render to offscreen windows at the origin.
    /// Prefer the screen of a real full-screen window, then a unique size match.
    static func resolve(in list: [DisplayInfo], screenID: CGDirectDisplayID?, size: CGSize,
                        preview: Bool) -> DisplayInfo? {
        if preview { return list.first }
        let current = list.first { $0.displayID == screenID }
        func matches(_ display: DisplayInfo, _ factor: CGFloat) -> Bool {
            abs(display.frame.width * factor - size.width) < 2 &&
                abs(display.frame.height * factor - size.height) < 2
        }
        let exact = list.filter { matches($0, 1) }
        if exact.count == 1 { return exact[0] }
        if exact.isEmpty {
            let pixels = list.filter { matches($0, $0.scale) }
            if pixels.count == 1 { return pixels[0] }
        }
        return current ?? list.first
    }
}

final class DisplayStyles {
    static let shared = DisplayStyles()
    static let changed = Notification.Name("local.xinggui.displayStylesChanged")
    static let domain = "local.xinggui.saver"
    private let defaults: UserDefaults
    private let key = "DisplayScenes.v1"

    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults ?? ScreenSaverDefaults(forModuleWithName: Self.domain)
            ?? UserDefaults(suiteName: Self.domain) ?? .standard
    }

    private var stored: [String: String] {
        defaults.dictionary(forKey: key) as? [String: String] ?? [:]
    }

    func style(for screen: DisplayInfo?) -> SceneStyle {
        guard let screen else { return .wheel }
        return stored[screen.key].flatMap(SceneStyle.init(rawValue:)) ?? screen.suggested
    }

    func save(_ changes: [String: SceneStyle], notify: Bool = true) {
        var values = stored
        for (key, style) in changes { values[key] = style.rawValue }
        defaults.set(values, forKey: key)
        defaults.synchronize()
        if notify { NotificationCenter.default.post(name: Self.changed, object: self) }
    }

    // Do not overwrite the choices for disconnected displays.
    func rememberNewScreens(_ screens: [DisplayInfo]) {
        let existing = stored
        var added: [String: SceneStyle] = [:]
        for screen in screens where existing[screen.key].flatMap(SceneStyle.init(rawValue:)) == nil {
            added[screen.key] = screen.suggested
        }
        if !added.isEmpty { save(added, notify: false) }
    }
}
