import Foundation

/// How Locked In reads: times, paces, distances, days and labels. Every number comes from the
/// API; this only turns it into text, and turns what was typed into metres and seconds.
nonisolated enum TrainingFormat {
    // MARK: - Times and paces

    /// 6600 -> "1:50:00", 1520 -> "25:20".
    static func duration(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    /// 313 -> "5:13 /km".
    static func pace(_ secondsPerKm: Int?) -> String {
        guard let secondsPerKm, secondsPerKm > 0 else { return "-" }
        return "\(duration(secondsPerKm)) /km"
    }

    /// [407, 437] -> "6:47 to 7:17 /km".
    static func paceRange(_ range: [Int]) -> String {
        guard let low = range.first, let high = range.last else { return "-" }
        if low == high { return pace(low) }
        return "\(duration(low)) to \(duration(high)) /km"
    }

    /// The prediction against the goal: 714 -> "7:54 slower than goal", -65 -> "1:05 faster than goal".
    static func versusGoal(_ seconds: Int) -> String {
        if seconds == 0 { return "Right on goal" }
        return "\(duration(abs(seconds))) \(seconds > 0 ? "slower" : "faster") than goal"
    }

    // MARK: - Distances

    /// Metres as kilometres in the region's style: 5000 -> "5 km", 4100 -> "4.1 km" (or "4,1 km").
    static func km(_ metres: Int?, locale: Locale = .current) -> String {
        guard let metres else { return "-" }
        return "\(number(Double(metres) / 1000, locale: locale)) km"
    }

    /// Kilometres as the API sends week totals: 9.1 -> "9.1", 11.0 -> "11".
    static func number(_ value: Double, locale: Locale = .current) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).grouping(.never).locale(locale))
    }

    /// What was typed in the distance field, in metres: "5", "5.2" and "5,2" all read as km.
    static func metres(fromKm text: String) -> Int? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty, let km = Double(cleaned), km > 0, km.isFinite else { return nil }
        return Int((km * 1000).rounded())
    }

    /// What was typed in the time field, in seconds: "25" is minutes, "25:30" minutes and
    /// seconds, "1:52:10" hours, minutes and seconds. A dot or a comma works as the colon too,
    /// so the decimal keypad can type it.
    static func seconds(fromDuration text: String) -> Int? {
        let cleaned = text.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ".", with: ":")
            .replacingOccurrences(of: ",", with: ":")
        guard !cleaned.isEmpty else { return nil }
        let parts = cleaned.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard (1...3).contains(parts.count), parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return nil }
        let numbers = parts.compactMap { Int($0) }
        guard numbers.count == parts.count else { return nil }
        let total: Int
        switch numbers.count {
        case 1:
            total = numbers[0] * 60
        case 2:
            guard numbers[1] < 60 else { return nil }
            total = numbers[0] * 60 + numbers[1]
        default:
            guard numbers[1] < 60, numbers[2] < 60 else { return nil }
            total = numbers[0] * 3600 + numbers[1] * 60 + numbers[2]
        }
        return total > 0 ? total : nil
    }

    /// Seconds back into what the time field shows: 1845 -> "30:45", 6600 -> "1:50:00".
    static func durationField(_ seconds: Int) -> String { duration(seconds) }

    // MARK: - Days

    /// "Wed 9 Dec"
    static func day(_ day: Day) -> String { HabitFormat.shortDay(day) }

    /// "7 to 13 Dec", "28 Dec to 3 Jan"
    static func weekRange(_ monday: Day) -> String {
        let sunday = monday.adding(days: 6)
        let month = { (d: Day) in d.date.formatted(.dateTime.month(.abbreviated)) }
        if monday.month == sunday.month { return "\(monday.day) to \(sunday.day) \(month(sunday))" }
        return "\(monday.day) \(month(monday)) to \(sunday.day) \(month(sunday))"
    }

    /// "moved from Wed", or "moved from Wed 2 Dec" when it came from another week.
    static func movedFrom(_ session: TrainingSession) -> String? {
        guard session.moved else { return nil }
        let from = session.plannedDate
        let sameWeek = from.monday == session.date.monday
        return "moved from \(sameWeek ? HabitFormat.weekdays[from.weekdayIndex] : day(from))"
    }

    /// The countdown line under the week number.
    static func countdown(_ overview: TrainingOverview) -> String {
        guard let plan = overview.plan else { return "" }
        if overview.today < plan.startDate { return "Starts \(day(plan.startDate))" }
        let left = overview.daysToRace
        if left > 1 { return "\(left) days to race day" }
        if left == 1 { return "Race day is tomorrow" }
        if left == 0 { return "Race day" }
        return "Race day was \(day(plan.raceDate))"
    }

    /// "09:30 to 18:00 Work" or "All day Mila's birthday", small under a day.
    static func event(_ event: TrainingEvent) -> String {
        let title = event.title ?? "Event"
        if event.allDay { return "All day · \(title)" }
        return "\(APIDate.time(event.start)) to \(APIDate.time(event.end)) · \(title)"
    }

    // MARK: - Sessions

    static func symbol(_ kind: TrainingKind) -> String {
        switch kind {
        case .run: "figure.run"
        case .gym: "dumbbell.fill"
        case .physio: "figure.flexibility"
        case .other: "circle.dashed"
        }
    }

    static func statusLabel(_ status: TrainingStatus) -> String {
        switch status {
        case .done: "Done"
        case .skipped: "Skipped"
        case .missed: "Missed"
        case .today: "Today"
        case .planned: "Planned"
        case .unknown: ""
        }
    }

    static func statusSymbol(_ status: TrainingStatus) -> String {
        switch status {
        case .done: "checkmark.circle.fill"
        case .skipped: "forward.fill"
        case .missed: "xmark.circle"
        case .today: "circle.dotted"
        case .planned, .unknown: "circle"
        }
    }

    /// The line Today shows under a linked habit: "Long run · 6 km easy, conversational",
    /// or the titles when a day holds more than one session of that habit.
    static func habitLine(_ sessions: [HabitDaySession]) -> String? {
        guard let first = sessions.first else { return nil }
        if sessions.count > 1 { return sessions.map(\.title).joined(separator: " + ") }
        guard var detail = first.detail?.trimmingCharacters(in: .whitespacesAndNewlines), !detail.isEmpty else { return first.title }
        if detail.hasSuffix(".") { detail.removeLast() }
        return "\(first.title) · \(detail)"
    }

    /// One logged run in a line: "5.2 km · 30:45 · 5:55 /km".
    static func runLine(_ run: TrainingRun) -> String {
        [km(run.distanceM), duration(run.durationS), pace(run.paceSPerKm)].joined(separator: " · ")
    }

    /// Effort and knee pain, when given: "Effort 6 · Knee 5/10".
    static func runFeel(_ run: TrainingRun) -> String? {
        var parts: [String] = []
        if let effort = run.effort { parts.append("Effort \(effort)") }
        if let knee = run.kneePain { parts.append("Knee \(knee)/10") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// A message for the toast after a move: the warnings for the new day, or that it fits.
    static func moveMessage(_ title: String, to day: Day, warnings: [TrainingWarning]) -> String {
        let moved = "\(title) moved to \(self.day(day))"
        guard !warnings.isEmpty else { return moved }
        return "\(moved). " + warnings.map(\.message).joined(separator: " ")
    }

    // MARK: - Runs that move a session

    /// "Wed" when `day` is in the same week as `other`, else "Wed 2 Dec".
    static func weekday(_ day: Day, near other: Day) -> String {
        day.monday == other.monday ? HabitFormat.weekdays[day.weekdayIndex] : self.day(day)
    }

    /// Sentences for a toast: one stays bare like the other toasts ("Run deleted"); more get
    /// their full stops.
    static func sentences(_ parts: [String]) -> String {
        let trimmed = parts.map { $0.hasSuffix(".") ? String($0.dropLast()) : $0 }.filter { !$0.isEmpty }
        guard trimmed.count > 1 else { return trimmed.first ?? "" }
        return trimmed.joined(separator: ". ") + "."
    }

    /// After a run logged by hand: what it was, where its session came from, the knee hint and
    /// the rule warnings on the new day.
    /// "Run logged: 5 km in 30:00. Easy run + strides moved from Wed 16 Dec to Wed 9 Dec. ..."
    static func loggedMessage(_ run: TrainingRun) -> String {
        var parts = ["Run logged: \(km(run.distanceM)) in \(duration(run.durationS))"]
        if let from = run.movedFrom {
            parts.append("\(run.sessionTitle ?? "The session") moved from \(weekday(from, near: run.date)) to \(weekday(run.date, near: from))")
        }
        if let knee = run.kneePain, knee >= 4 {
            parts.append("Knee \(knee)/10: the next longer run gets a hint")
        }
        return sentences(parts + run.ruleWarnings.map(\.message))
    }

    /// After counting an extra run for a session (attach).
    /// "Tue 4 km now counts for Long run, moved from Sun to Tue. Pull is on Tue too: ..."
    static func attachMessage(_ run: TrainingRun, session: TrainingSession) -> String {
        var first = "\(weekday(run.date, near: session.plannedDate)) \(km(run.distanceM)) now counts for \(session.title)"
        if let from = run.movedFrom {
            first += ", moved from \(weekday(from, near: run.date)) to \(weekday(run.date, near: from))"
        }
        return sentences([first] + run.ruleWarnings.map(\.message))
    }

    // MARK: - Apple Health import

    /// The toast after an import that brought runs, nil when nothing is new. Days are weekdays
    /// within this week. "Imported Thu 4.1 km, counted for Easy run (moved from Wed)", with the
    /// rule warnings after it.
    static func importMessage(_ response: TrainingImportResponse, today: Day) -> String? {
        let fresh = response.newRuns
        guard !fresh.isEmpty else { return nil }
        let lines = fresh.compactMap { result -> String? in
            guard let run = result.run else { return nil }
            var line = "\(weekday(run.date, near: today)) \(km(run.distanceM))"
            if result.status == .merged {
                line += ", matched with the run you logged"
            } else if let title = run.sessionTitle {
                line += ", counted for \(title)"
                if let from = run.movedFrom { line += " (moved from \(weekday(from, near: run.date)))" }
            } else {
                line += " as an extra run"
            }
            return line
        }
        let head = lines.count == 1 ? "Imported \(lines[0])" : "Imported \(lines.count) runs: " + lines.joined(separator: "; ")
        var seen = Set<String>()
        let warnings = fresh.flatMap { $0.run?.ruleWarnings ?? [] }.map(\.message).filter { seen.insert($0).inserted }
        return sentences([head] + warnings)
    }

    /// One line about an import for Settings: "2 new, 1 already in Pozzy, 1 skipped".
    static func importSummary(_ response: TrainingImportResponse) -> String {
        let fresh = response.created + response.merged
        let known = response.exists + response.duplicate
        guard fresh + known + response.skipped + response.invalid > 0 else { return "No new runs in Apple Health" }
        var parts: [String] = []
        parts.append(fresh == 0 ? "No new runs" : "\(fresh) new")
        if known > 0 { parts.append("\(known) already in Pozzy") }
        if response.skipped > 0 { parts.append("\(response.skipped) skipped") }
        if response.invalid > 0 { parts.append("\(response.invalid) not readable") }
        return parts.joined(separator: ", ")
    }

    /// The Today card's line for a run to rate: "5:59 /km · Easy run + strides".
    static func rateLine(_ run: TrainingRun) -> String {
        "\(duration(run.durationS)) · \(pace(run.paceSPerKm)) · \(run.sessionTitle ?? "Extra run")"
    }
}
