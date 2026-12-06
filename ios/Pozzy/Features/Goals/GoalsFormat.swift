import Foundation

nonisolated enum GoalsFormat {
    static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    private static func month(_ day: Day) -> String {
        day.date.formatted(.dateTime.month(.abbreviated).locale(Locale(identifier: "en_GB")))
    }

    /// "Wed 2 Dec"
    static func shortDay(_ day: Day) -> String {
        "\(weekdays[day.weekdayIndex]) \(day.day) \(month(day))"
    }

    /// "This week", "Last week", "Next week", or "Week 47".
    static func weekTitle(_ weekStart: Day, current: Day) -> String {
        switch current.days(until: weekStart) / 7 {
        case 0: "This week"
        case -1: "Last week"
        case 1: "Next week"
        default: "Week \(weekStart.isoWeek)"
        }
    }

    /// "30 Nov to 6 Dec"
    static func weekRange(_ weekStart: Day) -> String {
        let end = weekStart.adding(days: 6)
        let startText = weekStart.month == end.month ? "\(weekStart.day)" : "\(weekStart.day) \(month(weekStart))"
        return "\(startText) to \(end.day) \(month(end))"
    }

    /// 3 -> "3", 2.5 -> "2.5"
    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }

    /// "1.5" and "1,5" both read as 1.5.
    static func parseNumber(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty else { return nil }
        return Double(cleaned)
    }

    /// The badge on a do that came over from an earlier day: "Rolled 3x" warns from two.
    static func rolled(_ item: GoalsDailyDo) -> String? {
        guard item.rollCount > 0 else { return nil }
        return item.warning ? "Rolled \(item.rollCount)x" : "Rolled"
    }
}
