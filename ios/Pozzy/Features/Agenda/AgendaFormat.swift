import Foundation

/// What a row on the day list stands for.
nonisolated enum AgendaItemKind: Sendable {
    /// A single iCloud event: editable.
    case event
    /// One occurrence of a recurring event: read-only in Pozzy.
    case recurring
    /// An iCloud event Pozzy wrote for a scheduled task.
    case linked
    /// A scheduled task that has no iCloud event yet.
    case task
}

/// One row of a day: an event or a scheduled task, cut to that day. A timed item that covers the
/// whole day (a multi-day meeting on its middle days) is listed with the all-day items, as
/// Calendar does.
nonisolated struct AgendaDayItem: Identifiable, Hashable, Sendable {
    enum Source: Hashable, Sendable {
        case event(AgendaEvent)
        case task(AgendaScheduledTask)
    }

    let source: Source
    let day: Day

    var id: String {
        switch source {
        case .event(let event): "event-\(event.id)"
        case .task(let task): "task-\(task.id)"
        }
    }

    var title: String {
        switch source {
        case .event(let event): event.title
        case .task(let task): task.title
        }
    }

    var start: Date {
        switch source {
        case .event(let event): event.start
        case .task(let task): task.scheduledStart
        }
    }

    var end: Date {
        switch source {
        case .event(let event): event.end
        case .task(let task): task.scheduledEnd
        }
    }

    var location: String? {
        if case .event(let event) = source, let location = event.location, !location.isEmpty { return location }
        return nil
    }

    var kind: AgendaItemKind {
        switch source {
        case .task: .task
        case .event(let event): event.isRecurring ? .recurring : (event.taskId != nil ? .linked : .event)
        }
    }

    var startsToday: Bool { start >= AgendaFormat.dayStart(day) }
    var endsToday: Bool { end <= AgendaFormat.dayStart(day.adding(days: 1)) }

    var isAllDay: Bool {
        if case .event(let event) = source, event.allDay { return true }
        return !startsToday && !endsToday
    }

    /// The two lines of the time column: "09:00" over "09:30", "until" over "02:00" for an event
    /// that began the day before, "22:00" over "to Thu" for one that runs past midnight.
    var timeLines: (top: String, bottom: String) {
        if isAllDay { return ("all-day", "") }
        let top = startsToday ? AgendaFormat.time(start) : "until"
        let bottom = endsToday ? AgendaFormat.time(end) : "to " + AgendaFormat.weekday(Day(end.addingTimeInterval(-1)))
        return (top, bottom)
    }

    /// The grey line under the title.
    var meta: String {
        var parts: [String] = []
        if let location { parts.append(location) }
        switch kind {
        case .recurring: parts.append("Repeats")
        case .linked: parts.append("Linked task")
        case .task: parts.append("Scheduled task")
        case .event: break
        }
        return parts.joined(separator: " · ")
    }
}

nonisolated enum AgendaFormat {
    static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    static let weekdayLetters = ["M", "T", "W", "T", "F", "S", "S"]

    private static let english = Locale(identifier: "en_GB")

    /// Midnight in Amsterdam at the start of a day.
    static func dayStart(_ day: Day) -> Date {
        Calendar.pozzy.startOfDay(for: day.date)
    }

    static func time(_ date: Date) -> String { APIDate.time(date) }

    static func weekday(_ day: Day) -> String { weekdays[day.weekdayIndex] }

    /// "Wednesday 2 December 2026"
    static func longDay(_ day: Day) -> String {
        let month = day.date.formatted(Date.FormatStyle(locale: english, calendar: .pozzy, timeZone: Calendar.pozzy.timeZone).month(.wide))
        let weekday = day.date.formatted(Date.FormatStyle(locale: english, calendar: .pozzy, timeZone: Calendar.pozzy.timeZone).weekday(.wide))
        return "\(weekday) \(day.day) \(month) \(day.year)"
    }

    /// "Wed 2 Dec"
    static func shortDay(_ day: Day) -> String {
        let month = day.date.formatted(Date.FormatStyle(locale: english, calendar: .pozzy, timeZone: Calendar.pozzy.timeZone).month(.abbreviated))
        return "\(weekday(day)) \(day.day) \(month)"
    }

    /// "30 Nov to 6 Dec" for a week, without the weekday.
    static func weekRange(_ monday: Day) -> String {
        let sunday = monday.adding(days: 6)
        func dayMonth(_ day: Day) -> String {
            let month = day.date.formatted(Date.FormatStyle(locale: english, calendar: .pozzy, timeZone: Calendar.pozzy.timeZone).month(.abbreviated))
            return "\(day.day) \(month)"
        }
        return "\(dayMonth(monday)) to \(dayMonth(sunday))"
    }

    /// The lines of an event's detail, as Calendar writes them: one line for a day, two for a
    /// span ("from Wed 2 Dec 22:00" / "to Thu 3 Dec 02:00").
    static func whenLines(start: Date, end: Date, allDay: Bool) -> [String] {
        let first = Day(start)
        if allDay {
            let last = Day(end.addingTimeInterval(-1))
            if last <= first { return [longDay(first), "all-day"] }
            return ["from \(shortDay(first))", "to \(shortDay(last))", "all-day"]
        }
        let last = Day(end)
        if last == first || (last == first.adding(days: 1) && end == dayStart(last)) {
            return [longDay(first), "from \(time(start)) to \(time(end))"]
        }
        return ["from \(time(start)) \(shortDay(first))", "to \(time(end)) \(shortDay(last))"]
    }

    /// "45 min", "1 hr", "1 hr 30 min".
    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded())
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) hr" : "\(hours) hr \(rest) min"
    }

    /// "Synced 22:12", "Synced Mon 30 Nov 09:00", "Not synced yet".
    static func syncStatus(_ account: AgendaAccount?, today: Day) -> String {
        guard let account else { return "No calendar connected" }
        if !account.enabled { return "Calendar sync is off in Settings" }
        guard let synced = account.lastSyncedAt else { return "Not synced yet" }
        let day = Day(synced)
        if day == today { return "Synced \(time(synced))" }
        if day == today.adding(days: -1) { return "Synced yesterday \(time(synced))" }
        return "Synced \(shortDay(day)) \(time(synced))"
    }

    /// What to tell the user when a write fails. The recurring and no-account answers get a
    /// plain explanation; everything else shows the server's message.
    static func message(for error: any Error) -> String {
        if case APIError.server(let code, let message, _) = error {
            switch code {
            case "recurring_not_editable":
                return "This is one occurrence of a repeating event. Change it in Calendar on your iPhone; the change syncs back to Pozzy."
            case "calendar_not_configured":
                return "No calendar is connected, so Pozzy cannot write to iCloud. \(message)"
            default:
                return message
            }
        }
        return error.localizedDescription
    }

    /// Every item that touches a day: events overlapping it and scheduled tasks without an
    /// iCloud event of their own, all-day ones first, then by start time.
    static func items(on day: Day, events: [AgendaEvent], tasks: [AgendaScheduledTask]) -> [AgendaDayItem] {
        let from = dayStart(day)
        let to = dayStart(day.adding(days: 1))
        let linked = Set(events.compactMap(\.taskId))
        var items: [AgendaDayItem] = []
        for event in events where event.start < to && event.end > from {
            items.append(AgendaDayItem(source: .event(event), day: day))
        }
        for task in tasks where !linked.contains(task.id) && task.scheduledStart < to && task.scheduledEnd > from {
            items.append(AgendaDayItem(source: .task(task), day: day))
        }
        return items.sorted { a, b in
            if a.isAllDay != b.isAllDay { return a.isAllDay }
            if a.isAllDay { return a.title.localizedStandardCompare(b.title) == .orderedAscending }
            if a.start != b.start { return a.start < b.start }
            return a.title.localizedStandardCompare(b.title) == .orderedAscending
        }
    }
}
