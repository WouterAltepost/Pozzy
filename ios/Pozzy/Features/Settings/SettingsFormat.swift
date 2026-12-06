import Foundation

/// Text for the Settings rows. Times of day are "HH:mm" strings, as the API stores them.
nonisolated enum SettingsFormat {
    static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    static let weekdayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// "Mon to Fri, 08:00 to 18:00", "Mon, Wed, Fri, 09:00 to 17:00", "No days".
    static func window(_ window: SettingsWorkingWindow?) -> String {
        guard let window else { return "" }
        return "\(days(window.days)), \(window.start) to \(window.end)"
    }

    /// ISO weekdays (Monday is 1) as a short phrase: runs of three or more read "Mon to Fri".
    static func days(_ isoDays: [Int]) -> String {
        let sorted = Array(Set(isoDays.filter { (1...7).contains($0) })).sorted()
        if sorted.isEmpty { return "No days" }
        if sorted.count == 7 { return "Every day" }
        var parts: [String] = []
        var runStart = sorted[0]
        var previous = sorted[0]
        func close() {
            let length = previous - runStart + 1
            if length >= 3 {
                parts.append("\(weekdays[runStart - 1]) to \(weekdays[previous - 1])")
            } else {
                parts.append(contentsOf: (runStart...previous).map { weekdays[$0 - 1] })
            }
        }
        for day in sorted.dropFirst() {
            if day == previous + 1 {
                previous = day
            } else {
                close()
                runStart = day
                previous = day
            }
        }
        close()
        return parts.joined(separator: ", ")
    }

    /// Minutes as hours: 960 -> "16h", 90 -> "1.5h".
    static func hours(_ minutes: Double) -> String {
        number(minutes / 60) + "h"
    }

    /// 16 -> "16", 1.5 -> "1.5"; always with a point, whatever the region.
    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "en_GB")))
    }

    /// Parse what was typed in a decimal field: "1,5" and "1.5" both read 1.5; empty is nil.
    static func parse(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !trimmed.isEmpty else { return nil }
        return Double(trimmed)
    }

    static func usd(_ value: Double) -> String {
        let digits = value > 0 && value < 0.01 ? 3 : 2
        return "$" + value.formatted(.number.precision(.fractionLength(digits)).locale(Locale(identifier: "en_US")))
    }

    static func count(_ n: Int, _ singular: String, _ plural: String? = nil) -> String {
        "\(n) \(n == 1 ? singular : (plural ?? singular + "s"))"
    }

    /// "14:05" today, "Yesterday 14:05", "Mon 30 Nov 14:05", in Amsterdam time.
    static func when(_ date: Date, now: Date = .now) -> String {
        let day = Day(date)
        let today = Day(now)
        let time = APIDate.time(date)
        switch day.days(until: today) {
        case 0: return time
        case 1: return "Yesterday \(time)"
        default: return "\(weekdays[day.weekdayIndex]) \(day.day) \(months[day.month - 1]) \(time)"
        }
    }

    /// A "HH:mm" string as a moment today in the device's calendar, for a time picker. The picker
    /// shows wall-clock time, so the device zone on both sides keeps "08:00" as 08:00.
    static func date(fromTime text: String) -> Date {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        let hour = parts.first ?? 0
        let minute = parts.count > 1 ? parts[1] : 0
        return Calendar.current.date(bySettingHour: min(23, max(0, hour)), minute: min(59, max(0, minute)), second: 0, of: .now) ?? .now
    }

    static func time(from date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    /// A job name as a phrase: "mail_sync" -> "Mail sync", "ai_cost_rollup" -> "AI cost rollup".
    static func jobName(_ name: String) -> String {
        let words = name.split(separator: "_").map { $0.lowercased() == "ai" ? "AI" : String($0) }
        let text = words.joined(separator: " ")
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }

    /// "wout.altepost" for a Gmail address, "wout@alpacaai" for another domain, as the web app
    /// names accounts; the tag from the environment is shown next to it.
    static func accountName(_ email: String) -> String {
        guard let at = email.firstIndex(of: "@") else { return email }
        let local = email[..<at]
        let domain = email[email.index(after: at)...].lowercased()
        if domain == "gmail.com" || domain == "googlemail.com" { return String(local) }
        let host = domain.split(separator: ".").dropLast().joined(separator: ".")
        return "\(local)@\(host.isEmpty ? domain : host)"
    }
}
