import Foundation

nonisolated enum CaptureFormat {
    static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    /// An event time from a proposal. With an offset it is exact; without one (Claude may leave
    /// it out) it is Amsterdam wall time, which is how the API reads it on confirm.
    static func dateTime(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespaces), !raw.isEmpty,
              let parsed = APIDate.parse(raw) else { return nil }
        if raw.count == 10 { return parsed }
        if raw.range(of: #"(Z|[+-]\d{2}:?\d{2})$"#, options: .regularExpression) != nil { return parsed }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let parts = utc.dateComponents([.year, .month, .day, .hour, .minute, .second], from: parsed)
        return Calendar.pozzy.date(from: parts)
    }

    /// The next full hour in Amsterdam: a sensible start for a new event.
    static func nextHour(after now: Date) -> Date {
        let calendar = Calendar.pozzy
        let base = calendar.dateInterval(of: .hour, for: now)?.start ?? now
        return base.addingTimeInterval(3600)
    }

    /// "1.5" and "1,5" both read as 1.5, whatever the keypad's decimal separator.
    static func parseNumber(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty else { return nil }
        return Double(cleaned)
    }

    /// 3 -> "3", 1.5 -> "1.5"
    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }

    /// "a, #b" to ["a", "b"]: trimmed, without a leading #, no duplicates (the API strips # too).
    static func tags(from text: String) -> [String] {
        var seen = Set<String>()
        return text.split(separator: ",").compactMap { part in
            var tag = part.trimmingCharacters(in: .whitespaces)
            while tag.hasPrefix("#") { tag.removeFirst() }
            guard !tag.isEmpty, seen.insert(tag.lowercased()).inserted else { return nil }
            return tag
        }
    }

    /// "22:11" today, "Tue 1 Dec 22:11" before.
    static func when(_ date: Date?, today: Day = .today()) -> String {
        guard let date else { return "" }
        let day = Day(date)
        if day == today { return APIDate.time(date) }
        let month = date.formatted(.dateTime.month(.abbreviated).locale(Locale(identifier: "en_GB")))
        return "\(weekdays[day.weekdayIndex]) \(day.day) \(month) \(APIDate.time(date))"
    }

    /// The line under a capture's text: what confirming would create.
    static func proposalLine(_ capture: CaptureItem) -> String {
        guard let proposal = capture.proposal else { return "Not proposed yet" }
        let fields = proposal.fields ?? CaptureFields()
        let name = (proposal.type == .tracker ? fields.tracker : fields.title) ?? ""
        if proposal.type == .tracker, let value = fields.value {
            return "\(proposal.type.title): \(name) \(number(value))"
        }
        return name.isEmpty ? proposal.type.title : "\(proposal.type.title): \(name)"
    }

    /// What a handled capture turned into, for its row: "Task created", "Discarded".
    static func outcome(_ capture: CaptureItem) -> String {
        switch capture.status {
        case .discarded: return "Discarded"
        case .new: return "Waiting"
        case .processed:
            switch capture.parsedType ?? capture.proposal?.type {
            case .tracker: return "Habit logged"
            case .event: return "Event scheduled"
            case let kind?: return "\(kind.title) created"
            case nil: return "Created"
            }
        }
    }

    /// The toast after a confirm: "Created task “call dentist”".
    static func created(_ result: CaptureConfirmResult) -> String {
        let kind = result.capture.parsedType ?? result.capture.proposal?.type ?? .task
        if kind == .tracker {
            let name = result.created.tracker ?? "habit"
            let value = result.created.value.map { " " + number($0) } ?? ""
            return "Logged \(name)\(value)"
        }
        let title = result.created.title.map { " “\($0)”" } ?? ""
        return "Created \(kind.title.lowercased())\(title)"
    }
}
