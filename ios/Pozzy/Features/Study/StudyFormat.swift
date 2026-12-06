import SwiftUI

/// How close a deadline or next step is. The thresholds are the web app's: overdue is red,
/// three days or less is orange.
nonisolated enum StudyUrgency: Sendable {
    case overdue, soon, later, done

    var color: Color {
        switch self {
        case .overdue: .red
        case .soon: .orange
        case .later, .done: .secondary
        }
    }
}

nonisolated enum StudyFormat {
    private static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// "Thu 3 Dec", with the year when it is not this year: "Fri 15 Jan 2027".
    static func day(_ day: Day, today: Day = .today()) -> String {
        let base = "\(weekdays[day.weekdayIndex]) \(day.day) \(months[day.month - 1])"
        return day.year == today.year ? base : "\(base) \(day.year)"
    }

    /// "Thu 3 Dec, 23:59" in Amsterdam time.
    static func dayTime(_ date: Date, today: Day = .today()) -> String {
        "\(day(Day(date), today: today)), \(APIDate.time(date))"
    }

    /// "Today", "Tomorrow", "Yesterday", "in 5 days", "3 days ago".
    static func relative(_ day: Day, today: Day = .today()) -> String {
        let diff = today.days(until: day)
        switch diff {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        case let n where n > 1: return "in \(n) days"
        default: return "\(-diff) days ago"
        }
    }

    static func urgency(_ day: Day, today: Day = .today(), done: Bool = false) -> StudyUrgency {
        if done { return .done }
        let diff = today.days(until: day)
        if diff < 0 { return .overdue }
        if diff <= 3 { return .soon }
        return .later
    }

    /// A next step two days out or closer is highlighted, as on the web app.
    static func stepIsSoon(_ day: Day?, today: Day = .today()) -> Bool {
        guard let day else { return false }
        return today.days(until: day) <= 2
    }

    /// 6.0 -> "6", 7.5 -> "7.5".
    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "en_GB")))
    }

    /// "FIN301 · Block 2 · 6 ECTS · 2 deadlines"
    static func courseMeta(_ course: StudyCourse) -> String {
        let count = course.deadlines?.count ?? 0
        let parts: [String?] = [
            course.code,
            course.period,
            course.ects.map { "\(number($0)) ECTS" },
            "\(count) deadline\(count == 1 ? "" : "s")",
        ]
        return parts.compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · ")
    }

    /// The short course name a deadline row shows: its code, or its name.
    static func courseLabel(code: String?, name: String?) -> String {
        if let code, !code.isEmpty { return code }
        return name ?? "No course"
    }

    static func taskStatus(_ raw: String) -> String {
        switch raw {
        case "inbox": "Inbox"
        case "todo": "To do"
        case "scheduled": "Scheduled"
        case "done": "Done"
        case "dropped": "Dropped"
        default: raw.capitalized
        }
    }

    /// Trimmed text, or nil when empty: optional fields go to the API as null.
    static func clean(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

nonisolated extension StudyDeadline {
    var dueDay: Day { Day(dueAt) }
    var courseLabel: String { StudyFormat.courseLabel(code: courseCode, name: courseName) }
}
