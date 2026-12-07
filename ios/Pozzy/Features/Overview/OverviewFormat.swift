import Foundation

/// Text formatting for the Overview widgets. Every date reads in Amsterdam time.
nonisolated enum OverviewFormat {
    private static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    private static let longWeekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    private static let longMonths = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

    /// "Wednesday 2 December · Week 49", the line above the widgets.
    static func dateline(_ day: Day) -> String {
        "\(longWeekdays[day.weekdayIndex]) \(day.day) \(longMonths[day.month - 1]) · Week \(day.isoWeek)"
    }

    /// "Mon 30 Nov"
    static func shortDay(_ day: Day) -> String {
        "\(weekdays[day.weekdayIndex]) \(day.day) \(months[day.month - 1])"
    }

    /// "Today", "Tomorrow", "Yesterday", "Fri" within the week ahead, otherwise "Mon 30 Nov".
    static func relativeDay(_ day: Day, today: Day) -> String {
        let diff = today.days(until: day)
        switch diff {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        case 2..<7: return weekdays[day.weekdayIndex]
        default: return shortDay(day)
        }
    }

    /// "Today 14:30", "Fri 23:59", "Mon 14 Dec 09:00".
    static func dayTime(_ date: Date, today: Day) -> String {
        "\(relativeDay(Day(date), today: today)) \(APIDate.time(date))"
    }

    /// Minutes as hours: 690 -> "11.5h", 960 -> "16h", 15 -> "0.25h".
    static func hours(_ minutes: Int) -> String {
        let value = Double(minutes) / 60
        return value.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "en_GB"))) + "h"
    }

    /// Dollars with two decimals, or three below a cent so small spend does not read as zero.
    static func usd(_ value: Double) -> String {
        let digits = value > 0 && value < 0.01 ? 3 : 2
        return "$" + value.formatted(.number.precision(.fractionLength(digits)).locale(Locale(identifier: "en_US")))
    }

    /// 3 -> "3", 2.5 -> "2.5".
    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "en_GB")))
    }

    /// "1 call", "3 calls".
    static func count(_ n: Int, _ singular: String, _ plural: String? = nil) -> String {
        "\(n) \(n == 1 ? singular : (plural ?? singular + "s"))"
    }

    /// A readable name for the `feature` column of `ai_calls`.
    static func featureName(_ key: String) -> String {
        switch key {
        case "classify_emails", "mail_classify": "Email classification"
        case "daily_briefing", "briefing": "Daily briefing"
        case "briefing_reply": "Briefing replies"
        case "rank_slots", "scheduling": "Slot ranking"
        case "plan_week": "Week planning"
        case "plan_constraints": "Planning rules"
        case "suggest_dos", "three_dos": "Do suggestions"
        case "capture_parse", "capture": "Quick capture"
        case "weekly_review": "Weekly reflection"
        case "weekly_report": "Weekly report"
        case "smoke": "Connection test"
        default: capitalizedFirst(key.replacingOccurrences(of: "_", with: " "))
        }
    }

    /// "wout.altepost" for a Gmail address, "wout@alpacaai" for a domain, as the web app names accounts.
    static func accountName(email: String?, label: String?) -> String {
        guard let email, let at = email.firstIndex(of: "@") else { return label ?? "" }
        let local = email[..<at]
        let domain = email[email.index(after: at)...]
        if domain.lowercased() == "gmail.com" || domain.lowercased() == "googlemail.com" { return String(local) }
        let host = domain.split(separator: ".").dropLast().joined(separator: ".")
        return "\(local)@\(host.isEmpty ? String(domain) : host)"
    }

    /// "mail classify" -> "Mail classify".
    static func capitalizedFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }
}
