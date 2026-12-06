import Foundation
import Testing
@testable import Pozzy

/// Fixtures are real answers of the local API (`GET /api/tasks?include_closed=1`,
/// `POST /api/tasks/<id>/suggest-slot` with AI off), trimmed to four tasks.
struct TasksDecodingTests {
    static let list = #"""
    {"data": [{"area_id": null, "calendar_uid": null, "completed_at": null, "created_at": "2026-12-02T22:10:42+01:00", "description": null, "due_date": null, "estimated_minutes": null, "id": "236741b3-ced4-4319-81d6-6b404d5ea3e6", "important": false, "quadrant": "eliminate", "scheduled_end": null, "scheduled_start": null, "source": "manual", "source_ref": null, "status": "inbox", "tags": [], "title": "Clean up downloads folder", "updated_at": "2026-12-02T22:10:42+01:00", "urgent": false}, {"area_id": "214aa5d8-84bb-4e87-b7ae-fec50271a785", "calendar_uid": null, "completed_at": null, "created_at": "2026-12-02T22:10:42+01:00", "description": "Methods and data sections, send to supervisor", "due_date": "2026-11-30", "estimated_minutes": 120, "id": "71b223f2-6dbc-408b-907f-033da17d8ead", "important": true, "quadrant": "do", "scheduled_end": null, "scheduled_start": null, "source": "manual", "source_ref": null, "status": "todo", "tags": ["thesis"], "title": "Submit thesis chapter 2", "updated_at": "2026-12-02T22:10:42+01:00", "urgent": true}, {"area_id": "14b3f227-4f75-4af5-8e50-cd6293b115e0", "calendar_uid": null, "completed_at": null, "created_at": "2026-12-02T22:10:42+01:00", "description": null, "due_date": "2026-12-03", "estimated_minutes": 90, "id": "50f58f6c-3801-41a0-ada0-45596182af93", "important": true, "quadrant": "schedule", "scheduled_end": "2026-12-03T14:30:00+01:00", "scheduled_start": "2026-12-03T13:00:00+01:00", "source": "manual", "source_ref": null, "status": "scheduled", "tags": ["UDefine"], "title": "Prepare client demo for UDefine", "updated_at": "2026-12-02T22:10:53+01:00", "urgent": false}, {"area_id": "14b3f227-4f75-4af5-8e50-cd6293b115e0", "calendar_uid": null, "completed_at": "2026-12-02T22:10:42.275626+01:00", "created_at": "2026-12-02T22:10:42+01:00", "description": null, "due_date": null, "estimated_minutes": null, "id": "353d8b5f-413a-43de-ab65-d9dedf1b00f8", "important": false, "quadrant": "eliminate", "scheduled_end": null, "scheduled_start": null, "source": "manual", "source_ref": null, "status": "done", "tags": [], "title": "Old finished task", "updated_at": "2026-12-02T22:10:42+01:00", "urgent": false}], "error": null}
    """#

    static let slots = #"""
    {"data": {"candidates_considered": 20, "duration_minutes": 120, "ranked_by": "deterministic", "slots": [{"day_label": "Thu 03 Dec", "end": "2026-12-03T10:00:00+01:00", "reason": "Tomorrow, morning focus time, after the due date, nothing earlier was free, in a long free block", "reason_hints": ["morning", "tomorrow", "gap_start", "long_gap", "empty_day"], "start": "2026-12-03T08:00:00+01:00"}, {"day_label": "Fri 04 Dec", "end": "2026-12-04T10:00:00+01:00", "reason": "Morning focus time, after the due date, nothing earlier was free, in a long free block", "reason_hints": ["morning", "gap_start", "long_gap", "empty_day"], "start": "2026-12-04T08:00:00+01:00"}, {"day_label": "Mon 07 Dec", "end": "2026-12-07T10:00:00+01:00", "reason": "Morning focus time, after the due date, nothing earlier was free, in a long free block", "reason_hints": ["morning", "gap_start", "long_gap", "empty_day"], "start": "2026-12-07T08:00:00+01:00"}], "task_id": "71b223f2-6dbc-408b-907f-033da17d8ead"}, "error": null}
    """#

    static func decodeList() throws -> [TaskItem] {
        try API.unwrap(Data(list.utf8), status: 200, decoder: API.makeDecoder())
    }

    @Test func `decodes the task list`() throws {
        let tasks = try Self.decodeList()
        #expect(tasks.count == 4)
        let inbox = tasks[0]
        #expect(inbox.status == .inbox)
        #expect(inbox.dueDate == nil)
        #expect(inbox.quadrant == .eliminate)

        let thesis = tasks[1]
        #expect(thesis.quadrant == .doFirst)
        #expect(thesis.urgent && thesis.important)
        #expect(thesis.dueDate == Day("2026-11-30"))
        #expect(thesis.estimatedMinutes == 120)
        #expect(thesis.tags == ["thesis"])
        #expect(thesis.description == "Methods and data sections, send to supervisor")

        let demo = tasks[2]
        #expect(demo.status == .scheduled)
        let start = try #require(demo.scheduledStart)
        #expect(APIDate.time(start) == "13:00")
        #expect(demo.scheduledEnd.map(APIDate.time) == "14:30")

        let done = tasks[3]
        #expect(done.isDone && done.isClosed)
        #expect(done.completedAt != nil)
    }

    @Test func `decodes slot suggestions and sends a slot back unchanged`() throws {
        let result: TasksSlotSuggestion = try API.unwrap(Data(Self.slots.utf8), status: 200, decoder: API.makeDecoder())
        #expect(result.durationMinutes == 120)
        #expect(result.candidatesConsidered == 20)
        #expect(!result.rankedByClaude)
        #expect(result.slots.count == 3)
        let first = result.slots[0]
        #expect(first.dayLabel == "Thu 03 Dec")
        #expect(first.reasonHints.contains("morning"))
        #expect(APIDate.format(first.start) == "2026-12-03T08:00:00+01:00")
        #expect(TasksFormat.timeRange(first.start, first.end) == "08:00 to 10:00")

        let body = try encode(TasksScheduleBody(start: first.start, end: first.end))
        #expect(body["start"] as? String == "2026-12-03T08:00:00+01:00")
        #expect(body["end"] as? String == "2026-12-03T10:00:00+01:00")
    }

    @Test func `groups by due date like the web app`() throws {
        let tasks = try Self.decodeList()
        let today = try #require(Day("2026-12-02"))
        let sections = TasksFormat.sections(tasks, today: today)
        #expect(sections.map(\.section) == [.overdue, .tomorrow, .none, .done])
        #expect(sections[0].tasks.map(\.title) == ["Submit thesis chapter 2"])
        #expect(sections[3].tasks.map(\.title) == ["Old finished task"])

        // A task ticked a moment ago stays in its group until it lingers no more.
        let lingering = TasksFormat.sections(tasks, today: today, lingering: ["353d8b5f-413a-43de-ab65-d9dedf1b00f8"])
        #expect(lingering.map(\.section) == [.overdue, .tomorrow, .none])
    }

    @Test func `the matrix always has four quadrants`() throws {
        let tasks = try Self.decodeList()
        let matrix = TasksFormat.quadrants(tasks)
        #expect(matrix.quadrants.map(\.quadrant) == [.doFirst, .schedule, .delegate, .eliminate])
        #expect(matrix.quadrants[0].tasks.count == 1)
        #expect(matrix.quadrants[2].tasks.isEmpty)
        #expect(matrix.quadrants[3].tasks.map(\.title) == ["Clean up downloads folder"])
        #expect(matrix.done.map(\.title) == ["Old finished task"])
        #expect(TaskQuadrant(urgent: true, important: false) == .delegate)
        #expect(TaskQuadrant.schedule.important && !TaskQuadrant.schedule.urgent)
    }

    @Test func `the task body sends nulls so an edit can clear a field`() throws {
        let body = TasksBody(title: "Pay rent", description: nil, areaId: nil, tags: TasksFormat.tags(from: "home, #money, home"),
                             urgent: true, important: false, status: .todo, dueDate: nil, estimatedMinutes: nil)
        let json = try encode(body)
        #expect(json["title"] as? String == "Pay rent")
        #expect(json["status"] as? String == "todo")
        #expect(json["tags"] as? [String] == ["home", "money"])
        for key in ["due_date", "area_id", "estimated_minutes", "description"] {
            #expect(json.keys.contains(key))
            #expect(json[key] is NSNull)
        }

        let dated = TasksBody(title: "x", description: "y", areaId: "a", tags: [], urgent: false, important: true,
                              status: .inbox, dueDate: Day("2026-12-24"), estimatedMinutes: 45)
        let datedJSON = try encode(dated)
        #expect(datedJSON["due_date"] as? String == "2026-12-24")
        #expect(datedJSON["estimated_minutes"] as? Int == 45)
    }

    @Test func `due labels and minutes read like the web app`() throws {
        let today = try #require(Day("2026-12-02"))
        #expect(TasksFormat.dueLabel(today, today: today) == "Today")
        #expect(TasksFormat.dueLabel(today.adding(days: 1), today: today) == "Tomorrow")
        #expect(TasksFormat.dueLabel(today.adding(days: -1), today: today) == "Yesterday")
        #expect(TasksFormat.dueLabel(today.adding(days: 2), today: today) == "Fri 4 Dec")
        #expect(TasksFormat.dueTone(today.adding(days: -3), today: today) == .danger)
        #expect(TasksFormat.dueTone(today.adding(days: 1), today: today) == .warn)
        #expect(TasksFormat.minutes(45) == "45 min")
        #expect(TasksFormat.minutes(120) == "2 h")
        #expect(TasksFormat.minutes(90) == "1 h 30 min")
    }

    private func encode(_ value: some Encodable) throws -> [String: Any] {
        let data = try API.makeEncoder().encode(value)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
}
