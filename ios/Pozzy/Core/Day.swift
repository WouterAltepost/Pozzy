import Foundation

extension Calendar {
    /// Europe/Amsterdam, weeks start on Monday, ISO week numbers. Every "today" in the app
    /// uses this calendar so the phone agrees with the server.
    nonisolated static let pozzy: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        calendar.locale = Locale(identifier: "en_GB")
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }()
}

/// A calendar day as the API sends it ("2026-12-01"), without a time or a time zone.
nonisolated struct Day: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    let year: Int
    let month: Int
    let day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    init?(_ iso: String) {
        let parts = iso.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    init(_ date: Date, calendar: Calendar = .pozzy) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year!, month: parts.month!, day: parts.day!)
    }

    static func today(now: Date = .now) -> Day { Day(now) }

    var iso: String { String(format: "%04d-%02d-%02d", year, month, day) }
    var description: String { iso }

    /// Noon on this day in Amsterdam: safe to format in any nearby time zone.
    var date: Date {
        Calendar.pozzy.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    func adding(days count: Int) -> Day {
        Day(Calendar.pozzy.date(byAdding: .day, value: count, to: date)!)
    }

    /// Monday is 0, Sunday is 6 (the API's weekday bitmask uses the same order).
    var weekdayIndex: Int { (Calendar.pozzy.component(.weekday, from: date) + 5) % 7 }

    var monday: Day { adding(days: -weekdayIndex) }

    var isoWeek: Int { Calendar.pozzy.component(.weekOfYear, from: date) }

    func days(until other: Day) -> Int {
        Calendar.pozzy.dateComponents([.day], from: date, to: other.date).day ?? 0
    }

    static func < (lhs: Day, rhs: Day) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let day = Day(raw) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a date: \(raw)")
        }
        self = day
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(iso)
    }
}
