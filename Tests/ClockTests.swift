import AppKit
import QuartzCore

@main
struct ClockTests {
    static let zone = TimeZone(identifier: "Asia/Shanghai")!
    static func instant(_ value: String) -> Date {
        ISO8601DateFormatter().date(from: value + "+08:00")!
    }

    static func checkTime() {
        precondition(ChineseTime.number(0) == "零")
        precondition(ChineseTime.number(10) == "十")
        precondition(ChineseTime.number(11) == "十一")
        precondition(ChineseTime.number(20) == "二十")
        precondition(ChineseTime.number(59) == "五十九")
        precondition(ChineseTime.year(2000) == "二〇〇〇年")
        let yearEnd = instant("2026-12-31T23:59:59")
        let before = ClockTime(yearEnd, timeZone: zone)
        let after = ClockTime(yearEnd.addingTimeInterval(1), timeZone: zone)
        precondition(before.reading == "二〇二六年十二月 三十一日 星期四 二十三时 五十九分 五十九秒")
        precondition(after.reading == "二〇二七年一月 一日 星期五 零时 零分 零秒")
        precondition(ClockTime(instant("2024-02-29T18:08:05"), timeZone: zone).days == 29)
        precondition(ClockTime(instant("2025-02-28T18:08:05"), timeZone: zone).days == 28)
        precondition(ClockTime(instant("2025-04-30T18:08:05"), timeZone: zone).days == 30)
        precondition(ClockTime(yearEnd, timeZone: TimeZone(secondsFromGMT: 0)!)[.hour] == 15)
        for name in ["Asia/Kathmandu", "America/New_York", "Pacific/Auckland", "Asia/Shanghai"] {
            let tz = TimeZone(identifier: name)!
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = tz
            for epoch in [-3786825599.0, -1, 0, 1, 1793512799, 1793512800, 1805007600] {
                let date = Date(timeIntervalSince1970: epoch + 0.7)
                let components = calendar.dateComponents([.hour, .minute, .second], from: date)
                let tick = LocalTick(date, timeZone: tz)
                precondition(tick.hour == components.hour && tick.minute == components.minute &&
                             tick.secondOfMinute == components.second)
            }
        }
        for dial in Dial.allCases {
            let labels = dial.labels(days: 31)
            precondition(labels.count == [12, 31, 7, 24, 60, 60][dial.rawValue])
            precondition(Set(labels).count == labels.count)
        }
    }

    static func checkGeometry() {
        for (w, h) in [(2056, 1329), (2560, 1600), (2560, 1440), (1280, 800), (3440, 1440), (900, 1440), (320, 200)] {
            let size = CGSize(width: w, height: h)
            let layout = Composition(size: size)
            let r = 490 * layout.scale
            let x = layout.center.x, y = layout.center.y
            precondition(x - r > 0 && x + r < size.width && y - r > 0 && y + r < size.height)
            precondition(layout.imageFrame.insetBy(dx: -0.001, dy: -0.001).contains(CGRect(origin: .zero, size: size)))
            if w > h {
                precondition(x + r < layout.palm.x)
            }
            if w > 1800 && w < 3000 {
                let safe = Composition(size: size, safeArea: NSEdgeInsets(top: 32, left: 0, bottom: 75, right: 0))
                precondition(safe.center.y - 490 * safe.scale > 75)
                precondition(safe.center.y + 490 * safe.scale < size.height - 32)
            }
        }
    }

    static func checkMotion() {
        let face = ClockFace()
        let time = instant("2024-02-29T23:59:59")
        face.update(time, reducedMotion: false)
        let seconds = face.layer.sublayers!.last!
        let days = face.layer.sublayers![3]
        precondition(days.sublayers!.count == 29)
        let start = seconds.affineTransform()
        face.update(time.addingTimeInterval(1.2), reducedMotion: false)
        let middle = seconds.affineTransform()
        face.update(time.addingTimeInterval(1.6), reducedMotion: false)
        let end = seconds.affineTransform()
        precondition(days.sublayers!.count == 31)
        precondition(start.b < middle.b && middle.b < end.b && abs(end.b) < 1e-6)
        face.update(time.addingTimeInterval(2), reducedMotion: true)
        precondition(abs(seconds.affineTransform().b - sin(.pi / 30)) < 1e-6)
        face.update(time.addingTimeInterval(3601), reducedMotion: false)
        precondition(abs(seconds.affineTransform().b) < 1e-6)
    }

    static func main() {
        _ = NSApplication.shared
        checkTime()
        checkGeometry()
        checkMotion()
        print("✓ 中文时间、跨年、闰日、月末、时区、七种屏幕尺寸、跨零动画、减少动态效果、唤醒校时")
    }
}
