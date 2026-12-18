import AppKit
import QuartzCore
import IOSurface

@main
struct Visual {
    static func main() throws {
        _ = NSApplication.shared
        let dir = URL(fileURLWithPath: CommandLine.arguments[1])
        let date = ISO8601DateFormatter().date(from: "2026-12-16T18:23:57+08:00")!
        let all = Dial.allCases.flatMap { $0.labels(days: 31) }.joined()
        precondition(Set(all).isSubset(of: Set(TexturePack.glyphs)))
        precondition(Set(ChineseTime.year(2000)).isSubset(of: Set(TexturePack.yearGlyphs)))
        for small in [false, true] {
            let pack = try TexturePack(directory: dir, small: small, direct: false)
            precondition(pack.activeWheel == nil)
            let skyScene = Scene(pack: pack, style: .sky)
            precondition(skyScene.root.sublayers?.count == 1 && pack.activeWheel == nil)
            weak var released: WheelTextures?
            autoreleasepool {
                let first = Scene(pack: pack)
                let other = Scene(pack: pack)
                withExtendedLifetime((first, other)) {
                    released = pack.activeWheel
                    precondition(released != nil && released === pack.wheel())
                }
            }
            precondition(released == nil && pack.activeWheel == nil)
            let scene = Scene(pack: pack)
            let size = small ? CGSize(width: 640, height: 400) : CGSize(width: 1600, height: 1000)
            scene.layout(size: size)
            scene.update(date: date, elapsed: 0)
            let img = paint(size, scale: 1) { scene.root.render(in: $0) }
            let file = URL(fileURLWithPath: small ? "build/thumb-check.png" : "build/saver-check.png")
            try NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(to: file)
            scene.tickSaver(date: date.addingTimeInterval(1), fps: 30, reducedMotion: false)
            let sky = scene.root.sublayers![0]
            let hand = scene.root.sublayers![1].sublayers!.last!
            precondition(sky.sublayers!.contains { $0.animation(forKey: "opacity") != nil })
            precondition(hand.animation(forKey: "step") != nil)
            let snapshot = hand.sublayers!.map { ObjectIdentifier($0) }
            for second in 2...62 {
                scene.tickSaver(date: date.addingTimeInterval(Double(second)), fps: 15, reducedMotion: true)
                precondition(hand.animation(forKey: "step") == nil)
            }
            precondition(hand.sublayers!.map { ObjectIdentifier($0) } == snapshot)
            precondition(sky.sublayers!.allSatisfy { ($0.animationKeys() ?? []).isEmpty })
            let seconds = ClockTime(date.addingTimeInterval(62))[.second]
            let labels = Dial.second.labels(days: 31)
            let letters = hand.sublayers!
            var index = 0
            for (i, label) in labels.enumerated() {
                for symbol in label {
                    let letter = letters[index]
                    let slot = (i == seconds ? TexturePack.glyphs.count : 0) + TexturePack.indices[symbol]!
                    precondition(letter.contentsRect == WheelTextures.rect(slot))
                    precondition(letter.position.x.isFinite && letter.position.y.isFinite)
                    index += 1
                }
            }
            precondition(letters.count == index && hand.affineTransform().a.isFinite)
        }
        #if arch(arm64)
        let live = try TexturePack(directory: dir, small: false)
        guard let surface = live.horizon as? IOSurface else { fatalError("Missing direct surface") }
        precondition(surface.planeCount == 2 && surface.width == 1586 && surface.height == 992)
        precondition(live.activeWheel == nil)
        #endif
        print("✓ 全屏与小图资源、文字覆盖、整分钟高亮、图层复用、减少动态效果")
    }
}
