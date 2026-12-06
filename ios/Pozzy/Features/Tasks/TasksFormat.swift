import Foundation

/// The list layout's groups, by when a task is due, as on the web app.
nonisolated enum TasksDueSection: String, CaseIterable, Identifiable, Sendable {
    case overdue, today, tomorrow, week, later, none, done

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overdue: "Overdue"
        case .today: "Today"
        case .tomorrow: "Tomorrow"
        case .week: "Next seven days"
        case .later: "Later"
        case .none: "No date"
        case .done: "Done"
        }
    }
}

/// How a due date reads: red when it has passed, orange today and tomorrow.
nonisolated enum TasksTone: Sendable {
    case neutral, warn, danger, ok, info
}

nonisolated enum TasksFormat {
    static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    /// "Wed 2 Dec"
    static func shortDay(_ day: Day) -> String {
        "\(weekdays[day.weekdayIndex]) \(day.day) \(day.date.formatted(.dateTime.month(.abbreviated).locale(Locale(identifier: "en_GB"))))"
    }

    /// "Today", "Tomorrow", "Yesterday", or "Fri 4 Dec".
    static func dueLabel(_ day: Day, today: Day) -> String {
        switch today.days(until: day) {
        case 0: "Today"
        case 1: "Tomorrow"
        case -1: "Yesterday"
        default: shortDay(day)
        }
    }

    static func dueTone(_ day: Day?, today: Day) -> TasksTone {
        guard let day else { return .neutral }
        let diff = today.days(until: day)
        if diff < 0 { return .danger }
        if diff <= 1 { return .warn }
        return .neutral
    }

    /// "90 min", "2 h", "1 h 30 min".
    static func minutes(_ value: Int) -> String {
        if value < 60 { return "\(value) min" }
        let hours = value / 60
        let rest = value % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }

    /// "08:00 to 10:00"
    static func timeRange(_ start: Date, _ end: Date) -> String {
        "\(APIDate.time(start)) to \(APIDate.time(end))"
    }

    /// "Today 13:00 to 14:30" or "Thu 3 Dec 13:00 to 14:30".
    static func scheduled(_ start: Date, _ end: Date?, today: Day) -> String {
        let day = Day(start)
        let label = dueLabel(day, today: today)
        guard let end else { return "\(label) \(APIDate.time(start))" }
        return "\(label) \(timeRange(start, end))"
    }

    static func section(for task: TaskItem, today: Day, treatAsOpen: Bool = false) -> TasksDueSection {
        if task.isClosed && !treatAsOpen { return .done }
        guard let due = task.dueDate else { return .none }
        let diff = today.days(until: due)
        if diff < 0 { return .overdue }
        if diff == 0 { return .today }
        if diff == 1 { return .tomorrow }
        if diff <= 7 { return .week }
        return .later
    }

    /// Within a group: urgent and important first, then the earliest due, then by title.
    static func rank(_ task: TaskItem) -> Int {
        TaskQuadrant(urgent: task.urgent, important: task.important) == .doFirst ? 0 : task.important ? 1 : task.urgent ? 2 : 3
    }

    static func sorted(_ tasks: [TaskItem]) -> [TaskItem] {
        tasks.sorted { a, b in
            let ra = rank(a), rb = rank(b)
            if ra != rb { return ra < rb }
            let da = a.dueDate?.iso ?? "9", db = b.dueDate?.iso ?? "9"
            if da != db { return da < db }
            return a.title.localizedStandardCompare(b.title) == .orderedAscending
        }
    }

    /// Groups in the web app's order, empty ones left out.
    static func sections(_ tasks: [TaskItem], today: Day, lingering: Set<String> = []) -> [(section: TasksDueSection, tasks: [TaskItem])] {
        var buckets: [TasksDueSection: [TaskItem]] = [:]
        for task in tasks {
            buckets[section(for: task, today: today, treatAsOpen: lingering.contains(task.id)), default: []].append(task)
        }
        return TasksDueSection.allCases.compactMap { key in
            guard let items = buckets[key], !items.isEmpty else { return nil }
            return (key, sorted(items))
        }
    }

    /// All four quadrants, empty ones included so the matrix keeps its shape. Closed tasks go to
    /// a Done group at the end (only present when completed tasks are shown).
    static func quadrants(_ tasks: [TaskItem], lingering: Set<String> = []) -> (quadrants: [(quadrant: TaskQuadrant, tasks: [TaskItem])], done: [TaskItem]) {
        let open = tasks.filter { !$0.isClosed || lingering.contains($0.id) }
        let done = tasks.filter { $0.isClosed && !lingering.contains($0.id) }
        let groups = TaskQuadrant.allCases.map { quadrant in
            (quadrant, sorted(open.filter { $0.quadrant == quadrant }))
        }
        return (groups, sorted(done))
    }

    /// "UDefine, #trading" to ["UDefine", "trading"]: trimmed, without a leading #, no duplicates.
    static func tags(from text: String) -> [String] {
        var seen = Set<String>()
        return text.split(separator: ",").compactMap { part in
            var tag = part.trimmingCharacters(in: .whitespaces)
            while tag.hasPrefix("#") { tag.removeFirst() }
            guard !tag.isEmpty, seen.insert(tag.lowercased()).inserted else { return nil }
            return tag
        }
    }
}
