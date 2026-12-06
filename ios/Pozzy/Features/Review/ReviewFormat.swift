import Foundation

nonisolated enum ReviewFormat {
    private static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    private static let english = Locale(identifier: "en_GB")

    /// "Thu 3 Dec"
    static func day(_ day: Day) -> String {
        "\(weekdays[day.weekdayIndex]) \(day.day) \(months[day.month - 1])"
    }

    /// "30 Nov"
    static func shortDay(_ day: Day) -> String {
        "\(day.day) \(months[day.month - 1])"
    }

    /// "This week", "Last week", or "Week 47".
    static func weekTitle(_ monday: Day, thisWeek: Day) -> String {
        if monday == thisWeek { return "This week" }
        if monday == thisWeek.adding(days: -7) { return "Last week" }
        return "Week \(monday.isoWeek)"
    }

    /// "Week 49 · 30 Nov to 6 Dec"
    static func weekRange(_ monday: Day) -> String {
        "Week \(monday.isoWeek) · \(shortDay(monday)) to \(shortDay(monday.adding(days: 6)))"
    }

    /// "Wed 2 Dec, 22:12" in Amsterdam time.
    static func dayTime(_ date: Date) -> String {
        "\(day(Day(date))), \(APIDate.time(date))"
    }

    /// 0.667 -> "67%", nil -> "-".
    static func percent(_ value: Double?) -> String {
        guard let value else { return "-" }
        return "\(Int((value * 100).rounded()))%"
    }

    /// 7.0 -> "7", 3.5 -> "3.5".
    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(english))
    }

    /// "4h", or "4h of 16h" when the area has a weekly target.
    static func hours(_ area: ReviewStats.Hours.Area) -> String {
        let base = "\(number(area.hours))h"
        guard let target = area.targetHours else { return base }
        return "\(base) of \(number(target))h"
    }
}
