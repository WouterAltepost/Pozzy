import Foundation

/// Datetimes from the API come in three shapes: "2026-12-01T14:30:00.123456+01:00" (Amsterdam
/// offset, from `utils.dates.iso`), naive "2026-12-01T13:30:00" (UTC `created_at` columns) and
/// plain "2026-12-01". All three parse here; plain dates become midnight in Amsterdam.
/// Fields that are only ever a calendar day should be decoded as `Day`, not `Date`.
nonisolated enum APIDate {
    static func parse(_ raw: String) -> Date? {
        let text = raw.trimmingCharacters(in: .whitespaces)
        if text.count == 10, let day = Day(text) {
            return Calendar.pozzy.startOfDay(for: day.date)
        }
        let pattern = /(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2})(?:\.(\d+))?)?(Z|[+-]\d{2}:?\d{2})?/
        guard let match = text.wholeMatch(of: pattern) else { return nil }
        var parts = DateComponents()
        parts.year = Int(match.1)
        parts.month = Int(match.2)
        parts.day = Int(match.3)
        parts.hour = Int(match.4)
        parts.minute = Int(match.5)
        parts.second = match.6.flatMap { Int($0) } ?? 0
        var zone = TimeZone(secondsFromGMT: 0)!
        if let designator = match.8, designator != "Z" {
            let digits = designator.dropFirst().filter(\.isNumber)
            let hours = Int(digits.prefix(2)) ?? 0
            let minutes = Int(digits.suffix(2)) ?? 0
            let sign = designator.first == "-" ? -1 : 1
            zone = TimeZone(secondsFromGMT: sign * (hours * 3600 + minutes * 60)) ?? zone
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        guard let date = calendar.date(from: parts) else { return nil }
        let fraction = match.7.flatMap { Double("0." + $0) } ?? 0
        return date.addingTimeInterval(fraction)
    }

    /// "2026-12-01T14:30:00+01:00": what the API accepts for datetimes.
    static func format(_ date: Date) -> String {
        let zone = Calendar.pozzy.timeZone
        let p = Calendar.pozzy.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let offset = zone.secondsFromGMT(for: date)
        let sign = offset < 0 ? "-" : "+"
        let hours = abs(offset) / 3600
        let minutes = (abs(offset) % 3600) / 60
        return String(format: "%04d-%02d-%02dT%02d:%02d:%02d%@%02d:%02d", p.year!, p.month!, p.day!, p.hour!, p.minute!, p.second!, sign, hours, minutes)
    }

    /// "14:30" in Amsterdam time.
    static func time(_ date: Date) -> String {
        let p = Calendar.pozzy.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", p.hour!, p.minute!)
    }

    /// The Amsterdam calendar day a moment falls on.
    static func day(_ date: Date) -> Day { Day(date) }
}
