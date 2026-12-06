import Foundation

nonisolated enum NoteFormat {
    static let weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// The second line of a row, as in Notes: the first line of text without markdown marks.
    static func preview(_ body: String) -> String {
        for raw in body.split(separator: "\n", omittingEmptySubsequences: true) {
            var line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") { continue }
            line = line.replacing(/^(#{1,6}|[-*+]|\d+[.)]|>)\s+/, with: "")
            line = line.replacing(/^\[[ xX]\]\s+/, with: "")
            line = line.replacing(/\[([^\]]+)\]\([^)]*\)/) { String($0.output.1) }
            line = line.replacing(/[*_`]/, with: "")
            line = line.trimmingCharacters(in: .whitespaces)
            if !line.isEmpty { return line }
        }
        return "No additional text"
    }

    /// Notes dates: the time today, "Yesterday", the weekday within a week, else 2/12/26.
    static func shortDate(_ date: Date?, now: Date = .now) -> String {
        guard let date else { return "" }
        let day = Day(date)
        let diff = day.days(until: Day(now))
        if diff <= 0 { return APIDate.time(date) }
        if diff == 1 { return "Yesterday" }
        if diff < 7 { return weekdays[day.weekdayIndex] }
        return "\(day.day)/\(day.month)/\(String(format: "%02d", day.year % 100))"
    }

    /// "Edited 2 Dec 2026 at 14:30" under a note.
    static func edited(_ date: Date?) -> String {
        guard let date else { return "" }
        let day = Day(date)
        return "Edited \(day.day) \(months[day.month - 1]) \(day.year) at \(APIDate.time(date))"
    }

    /// Tags as typed: trimmed, without a leading #, no duplicates, in the order given.
    static func cleanTags(_ tags: [String]) -> [String] {
        var result: [String] = []
        for tag in tags {
            var text = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            while text.hasPrefix("#") { text.removeFirst() }
            text = text.trimmingCharacters(in: .whitespaces)
            if !text.isEmpty, !result.contains(text) { result.append(text) }
        }
        return result
    }
}
