import Foundation

/// The proposal editor's state: every field of every type, so switching the type keeps what was
/// typed. Filled from the API's proposal, sent back as `{ type, fields }` on confirm.
nonisolated struct CaptureDraft: Hashable, Sendable {
    var kind: CaptureKind = .task
    var title = ""
    var notes = ""
    var noteBody = ""
    var area: String?
    var tagsText = ""
    var urgent = false
    var important = false
    var hasDue = false
    var dueDate: Date
    var minutesText = ""
    var start: Date
    var hasEnd = true
    var end: Date
    var targetText = ""
    var nextWeek = false
    var tracker = ""
    var trackerDate: Date
    var valueText = "1"
    var trackerNote = ""

    init(proposal: CaptureProposal?, now: Date = .now) {
        let today = Day(now)
        let startDefault = CaptureFormat.nextHour(after: now)
        dueDate = today.date
        start = startDefault
        end = startDefault.addingTimeInterval(3600)
        trackerDate = today.date
        guard let proposal else { return }
        let f = proposal.fields ?? CaptureFields()
        kind = proposal.type
        title = f.title ?? ""
        notes = f.description ?? ""
        noteBody = f.body ?? ""
        area = f.area
        tagsText = (f.tags ?? []).joined(separator: ", ")
        urgent = f.urgent ?? false
        important = f.important ?? false
        if let due = f.dueDate {
            hasDue = true
            dueDate = due.date
        }
        minutesText = f.estimatedMinutes.map(String.init) ?? ""
        if let parsed = CaptureFormat.dateTime(f.start) {
            start = parsed
            end = parsed.addingTimeInterval(3600)
        }
        if let parsedEnd = CaptureFormat.dateTime(f.end) {
            end = parsedEnd
        } else if kind == .event, f.end == nil, f.start != nil {
            hasEnd = false
        }
        targetText = f.targetValue.map { CaptureFormat.number($0) } ?? ""
        nextWeek = f.week == "next"
        tracker = f.tracker ?? ""
        if let day = f.date { trackerDate = day.date }
        valueText = CaptureFormat.number(f.value ?? 1)
        trackerNote = f.note ?? ""
    }

    /// Changing the type keeps the name: a title becomes the habit's name and back.
    mutating func switchKind(to new: CaptureKind) {
        guard new != kind else { return }
        if new == .tracker, tracker.isEmpty { tracker = title }
        if kind == .tracker, title.isEmpty { title = tracker }
        kind = new
    }

    // MARK: - Validation

    var minutes: Int? { Int(minutesText.trimmingCharacters(in: .whitespaces)) }
    var target: Double? { CaptureFormat.parseNumber(targetText) }
    var value: Double? { CaptureFormat.parseNumber(valueText) }

    /// Why Confirm is off, or nil when the draft can be sent.
    var problem: String? {
        switch kind {
        case .tracker:
            if tracker.trimmingCharacters(in: .whitespaces).isEmpty { return "Pick the habit to log." }
            if value == nil { return "The value is a number." }
        default:
            if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Give it a title." }
        }
        switch kind {
        case .task:
            let text = minutesText.trimmingCharacters(in: .whitespaces)
            if !text.isEmpty, !(minutes.map { (1...1440).contains($0) } ?? false) {
                return "The estimate is in whole minutes, 1 to 1440."
            }
        case .event:
            if hasEnd, end <= start { return "The end is before the start." }
        case .goal:
            let text = targetText.trimmingCharacters(in: .whitespaces)
            if !text.isEmpty, (target ?? -1) < 0 { return "The target is a number of zero or more." }
        default:
            break
        }
        return nil
    }

    var confirmBody: CaptureConfirmBody { CaptureConfirmBody(type: kind, fields: CaptureFieldsBody(draft: self)) }
}

nonisolated struct CaptureConfirmBody: Encodable, Sendable {
    let type: CaptureKind
    let fields: CaptureFieldsBody
}

/// Only the keys of the chosen type, with explicit nulls for empty optional fields, as the
/// API's pydantic models expect.
nonisolated struct CaptureFieldsBody: Encodable, Sendable {
    let draft: CaptureDraft

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ string: String) { stringValue = string }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        let d = draft
        let title = d.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let notes = d.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let tags = CaptureFormat.tags(from: d.tagsText)
        switch d.kind {
        case .task:
            try c.encode(title, forKey: Key("title"))
            try c.encode(notes.isEmpty ? nil : notes, forKey: Key("description"))
            try c.encode(d.area, forKey: Key("area"))
            try c.encode(tags, forKey: Key("tags"))
            try c.encode(d.urgent, forKey: Key("urgent"))
            try c.encode(d.important, forKey: Key("important"))
            try c.encode(d.hasDue ? Day(d.dueDate).iso : nil, forKey: Key("due_date"))
            try c.encode(d.minutes, forKey: Key("estimated_minutes"))
        case .event:
            try c.encode(title, forKey: Key("title"))
            try c.encode(d.start, forKey: Key("start"))
            try c.encode(d.hasEnd ? d.end : nil, forKey: Key("end"))
            try c.encode(d.area, forKey: Key("area"))
            try c.encode(notes.isEmpty ? nil : notes, forKey: Key("description"))
        case .goal:
            try c.encode(title, forKey: Key("title"))
            try c.encode(d.area, forKey: Key("area"))
            try c.encode(d.target, forKey: Key("target_value"))
            try c.encode(d.nextWeek ? "next" : "this", forKey: Key("week"))
        case .note:
            try c.encode(title, forKey: Key("title"))
            try c.encode(d.noteBody, forKey: Key("body"))
            try c.encode(d.area, forKey: Key("area"))
            try c.encode(tags, forKey: Key("tags"))
        case .tracker:
            let note = d.trackerNote.trimmingCharacters(in: .whitespacesAndNewlines)
            try c.encode(d.tracker.trimmingCharacters(in: .whitespaces), forKey: Key("tracker"))
            try c.encode(Day(d.trackerDate).iso, forKey: Key("date"))
            try c.encode(d.value ?? 1, forKey: Key("value"))
            try c.encode(note.isEmpty ? nil : note, forKey: Key("note"))
        }
    }
}
