import Foundation

nonisolated enum HoursFormat {
    static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    private static let english = Locale(identifier: "en_GB")

    /// The web app's minutesToHours: "45m", "2h", "2h 05m".
    static func minutes(_ value: Int) -> String {
        let total = max(0, value)
        let hours = total / 60
        let rest = total % 60
        if hours == 0 { return "\(rest)m" }
        return rest == 0 ? "\(hours)h" : "\(hours)h \(String(format: "%02d", rest))m"
    }

    /// The stopwatch: "04:09", "1:04:09".
    static func elapsed(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, secs) }
        return String(format: "%02d:%02d", minutes, secs)
    }

    /// "Mon 30 Nov"
    static func shortDay(_ day: Day) -> String {
        let month = day.date.formatted(Date.FormatStyle(locale: english, calendar: .pozzy, timeZone: Calendar.pozzy.timeZone).month(.abbreviated))
        return "\(weekdays[day.weekdayIndex]) \(day.day) \(month)"
    }

    /// "Today", "Yesterday" or "Mon 30 Nov".
    static func relativeDay(_ day: Day, today: Day) -> String {
        if day == today { return "Today" }
        if day == today.adding(days: -1) { return "Yesterday" }
        return shortDay(day)
    }

    /// "This week", "Last week" or "23 Nov to 29 Nov".
    static func week(_ monday: Day, today: Day) -> String {
        if monday == today.monday { return "This week" }
        if monday == today.monday.adding(days: -7) { return "Last week" }
        let sunday = monday.adding(days: 6)
        func dayMonth(_ day: Day) -> String {
            let month = day.date.formatted(Date.FormatStyle(locale: english, calendar: .pozzy, timeZone: Calendar.pozzy.timeZone).month(.abbreviated))
            return "\(day.day) \(month)"
        }
        return "\(dayMonth(monday)) to \(dayMonth(sunday))"
    }

    /// "pozzy, client" to ["pozzy", "client"]: trimmed, no empties, no repeats.
    static func tags(_ text: String) -> [String] {
        var out: [String] = []
        for part in text.split(separator: ",") {
            let tag = part.trimmingCharacters(in: .whitespacesAndNewlines)
            if !tag.isEmpty && !out.contains(tag) { out.append(tag) }
        }
        return out
    }

    /// Share of the target, 0...1, or nil without a target.
    static func progress(_ row: HoursAreaTotal) -> Double? {
        guard let target = row.targetMinutes, target > 0 else { return nil }
        return min(1, Double(row.minutes) / Double(target))
    }

    /// "11:00 to 12:45", or "Task done" for a completed task.
    static func suggestionTime(_ item: HoursSuggestion) -> String {
        guard let start = item.start, let end = item.end else { return "Task done" }
        return "\(APIDate.time(start)) to \(APIDate.time(end))"
    }
}
