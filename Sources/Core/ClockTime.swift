import Foundation

enum ChineseTime {
    private static let digits = Array("零一二三四五六七八九").map(String.init)
    static func number(_ value: Int) -> String {
        precondition((0...59).contains(value))
        if value < 10 { return digits[value] }
        let tens = value < 20 ? "十" : digits[value / 10] + "十"
        return tens + (value % 10 == 0 ? "" : digits[value % 10])
    }
    static func year(_ value: Int) -> String {
        String(value).compactMap(\.wholeNumberValue).map { $0 == 0 ? "〇" : digits[$0] }.joined() + "年"
    }
}

/// The order here is also the reading order along the illuminated radius.
enum Dial: Int, CaseIterable {
    case month, day, weekday, hour, minute, second

    func labels(days: Int) -> [String] {
        switch self {
        case .month: return (1...12).map { ChineseTime.number($0) + "月" }
        case .day: return (1...days).map { ChineseTime.number($0) + "日" }
        case .weekday: return "日一二三四五六".map { "星期" + String($0) }
        case .hour: return (0..<24).map { ChineseTime.number($0) + "时" }
        case .minute: return (0..<60).map { ChineseTime.number($0) + "分" }
        case .second: return (0..<60).map { ChineseTime.number($0) + "秒" }
        }
    }
}

/// Resolve the offset on every tick, including the first one after a time-zone
/// change or a DST transition. Only the calendar date needs a Gregorian lookup.
struct LocalTick {
    let date: Date
    let second: Int
    let startOfLocalDay: Int
    let hour: Int
    let minute: Int
    let secondOfMinute: Int

    init(_ date: Date, timeZone: TimeZone = .autoupdatingCurrent) {
        self.date = date
        second = Int(floor(date.timeIntervalSince1970))
        let local = second + timeZone.secondsFromGMT(for: date)
        let remainder = local % 86400
        let withinDay = remainder < 0 ? remainder + 86400 : remainder
        startOfLocalDay = local - withinDay
        hour = withinDay / 3600
        minute = withinDay / 60 % 60
        secondOfMinute = withinDay % 60
    }
}

struct ClockTime {
    let year: String
    let days: Int
    private let indices: [Int]

    init(_ date: Date, timeZone: TimeZone = .autoupdatingCurrent) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day, .weekday, .hour, .minute, .second], from: date)
        year = ChineseTime.year(c.year!)
        days = calendar.range(of: .day, in: .month, for: date)!.count
        indices = [c.month! - 1, c.day! - 1, c.weekday! - 1, c.hour!, c.minute!, c.second!]
    }

    subscript(_ dial: Dial) -> Int { indices[dial.rawValue] }

    var reading: String {
        year + Dial.allCases.map { $0.labels(days: days)[self[$0]] }.joined(separator: " ")
    }
}
