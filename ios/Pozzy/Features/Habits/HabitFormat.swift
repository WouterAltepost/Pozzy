import Foundation

/// How one day of a habit reads on the Today list.
nonisolated enum HabitDayState: Sendable {
    case none, future, skipped, done, part, off, open
}

nonisolated enum HabitFormat {
    static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    static let weekdayLetters = ["M", "T", "W", "T", "F", "S", "S"]

    /// 3 -> "3", 2.5 -> "2.5" (or "2,5" in a comma region, matching the decimal keypad),
    /// 1.333 -> "1.33".
    static func number(_ value: Double?, locale: Locale = .current) -> String {
        guard let value else { return "" }
        return value.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
    }

    /// "Tomorrow", "Fri", "in 9 days" for the next due day.
    static func nextDue(_ day: Day?, from today: Day) -> String {
        guard let day else { return "" }
        let diff = today.days(until: day)
        if diff <= 0 { return "Today" }
        if diff == 1 { return "Tomorrow" }
        if diff < 7 { return weekdays[day.weekdayIndex] }
        return "in \(diff) days"
    }

    /// "Mon 30 Nov"
    static func shortDay(_ day: Day) -> String {
        "\(weekdays[day.weekdayIndex]) \(day.day) \(day.date.formatted(.dateTime.month(.abbreviated)))"
    }

    /// The icon picker's order, as in the web app's editor.
    static let iconOrder = [
        "check", "barbell", "run", "walk", "sneaker", "bike", "swim", "stretch", "pill", "drop", "food",
        "coffee", "nodrink", "scales", "bed", "moon", "sun", "shower", "sauna", "tooth", "book", "brain",
        "pencil", "language", "guitar", "timer", "phone", "heart", "mood", "leaf", "plant", "flower",
    ]

    /// Phosphor names stored in `trackers.icon` (shared with the web app) to SF Symbols.
    static let symbols: [String: String] = [
        "check": "checkmark.circle", "barbell": "dumbbell", "run": "figure.run", "walk": "figure.walk",
        "sneaker": "shoe", "bike": "bicycle", "swim": "figure.pool.swim", "stretch": "figure.mind.and.body",
        "pill": "pills", "drop": "drop", "food": "fork.knife", "coffee": "cup.and.saucer",
        "nodrink": "wineglass", "scales": "scalemass", "bed": "bed.double", "moon": "moon",
        "sun": "sun.max", "shower": "shower", "sauna": "flame", "tooth": "mouth", "book": "book",
        "brain": "brain", "pencil": "pencil", "language": "character.bubble", "guitar": "guitars",
        "timer": "timer", "phone": "iphone.slash", "heart": "heart", "mood": "face.smiling",
        "leaf": "leaf", "plant": "tree", "flower": "camera.macro",
    ]
}

nonisolated extension Habit {
    var isWeekly: Bool { targetPeriod == .week }
    var isBool: Bool { type == .dailyBool }
    var isCount: Bool { type == .weeklyCount }
    var isValue: Bool { type == .numeric || type == .duration }

    var unitLabel: String {
        if type == .duration { return unit ?? "min" }
        return unit ?? ""
    }

    var symbol: String { HabitFormat.symbols[icon ?? ""] ?? "checkmark.circle" }

    func cell(on day: Day) -> HabitDay? { days.first { $0.date == day } }

    func state(on day: Day, today: Day) -> HabitDayState {
        guard let cell = cell(on: day) else { return .none }
        if cell.date > today { return .future }
        if cell.status == .skipped { return .skipped }
        if cell.met { return .done }
        if (cell.value ?? 0) > 0 { return .part }
        if !isWeekly && !cell.due { return .off }
        return .open
    }

    var scheduleLabel: String {
        if isWeekly {
            guard let target = targetValue else { return "Weekly" }
            return "\(HabitFormat.number(target))\(isCount ? "x" : " " + unitLabel) a week"
        }
        switch schedule {
        case .weekdays:
            let mask = scheduleDays ?? 0b1111111
            if mask == 0b0011111 { return "Weekdays" }
            if mask == 0b1100000 { return "Weekends" }
            return HabitFormat.weekdays.enumerated().filter { (mask >> $0.offset) & 1 == 1 }.map(\.element).joined(separator: ", ")
        case .everyNDays:
            return "Every \(scheduleN ?? 2) days"
        case .daily:
            return "Every day"
        }
    }

    /// The grey line under the name: week progress, today's value, next due day or schedule.
    func meta(on day: Day, today: Day) -> String {
        var parts: [String] = []
        if isWeekly {
            if let target = targetValue {
                parts.append("\(HabitFormat.number(weekTotal)) of \(HabitFormat.number(target))\(isCount ? "" : " " + unitLabel) this week")
            } else {
                parts.append("\(HabitFormat.number(weekTotal)) this week")
            }
        } else if !isBool {
            let value = cell(on: day)?.value ?? 0
            if value > 0 {
                let goal = targetValue.map { " / " + HabitFormat.number($0) } ?? ""
                parts.append("\(HabitFormat.number(value))\(goal) \(unitLabel)".trimmingCharacters(in: .whitespaces))
            } else if let target = targetValue {
                parts.append("Goal \(HabitFormat.number(target)) \(unitLabel)".trimmingCharacters(in: .whitespaces))
            }
        }
        if state(on: day, today: today) == .off {
            parts.append("Next " + HabitFormat.nextDue(nextDue, from: today).lowercased())
        } else if schedule != .daily && !isWeekly {
            parts.append(scheduleLabel)
        }
        return parts.joined(separator: " · ")
    }
}

/// The Today screen's split of the active habits for one day, as the web app does it.
nonisolated struct TodaySummary: Sendable {
    let due: [Habit]
    let notDue: [Habit]
    let weekly: [Habit]
    let counted: Int
    let done: Int

    init(habits: [Habit], day: Day) {
        let dayHabits = habits.filter { !$0.isWeekly }
        let due = dayHabits.filter { habit in
            guard let cell = habit.cell(on: day) else { return false }
            return cell.due || cell.met || cell.status == .skipped
        }
        let dueIDs = Set(due.map(\.id))
        self.due = due
        notDue = dayHabits.filter { !dueIDs.contains($0.id) }
        weekly = habits.filter(\.isWeekly)
        let counted = due.filter { $0.cell(on: day)?.status != .skipped }
        self.counted = counted.count
        done = counted.filter { $0.cell(on: day)?.met == true }.count
    }

    var allDone: Bool { counted > 0 && done == counted }
}
