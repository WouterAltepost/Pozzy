import Foundation
import Testing
@testable import Pozzy

/// Fixtures are real answers from the local API (with a CalDAV fake behind it), trimmed.
struct AgendaDecodingTests {
    static let day = """
    {"data": {"end": "2026-12-03T00:00:00+01:00", "events": [
      {"account_id": "e6c1817e-fc90-406b-9335-416d0b67ff1b", "all_day": true, "calendar_url": "https://caldav.local.test/cal/home/", "description": null, "end": "2026-12-03T00:00:00+01:00", "etag": "e4", "id": "bc1a55fc-bafe-4ee3-b75a-39d887f68ef3", "last_synced_at": "2026-12-02T22:12:11.049289+01:00", "location": null, "recurrence_id": null, "start": "2026-12-02T00:00:00+01:00", "task_id": null, "title": "Mum's birthday", "uid": "faea7505-0c44-4c78-b11a-b040e8d4e499"},
      {"account_id": "e6c1817e-fc90-406b-9335-416d0b67ff1b", "all_day": false, "calendar_url": "https://caldav.local.test/cal/uni/", "description": null, "end": "2026-12-02T12:45:00+01:00", "etag": "e9", "id": "018147e6-9dd9-48d4-bdd9-88a3c792bb45", "last_synced_at": "2026-12-02T22:12:11.049289+01:00", "location": "Ruppert 042", "recurrence_id": "2026-12-02T10:00:00+00:00", "start": "2026-12-02T11:00:00+01:00", "task_id": null, "title": "Statistics lecture", "uid": "local-lecture-weekly"},
      {"account_id": "e6c1817e-fc90-406b-9335-416d0b67ff1b", "all_day": false, "calendar_url": "https://caldav.local.test/cal/home/", "description": "Bring the insurance card.", "end": "2026-12-02T14:45:00+01:00", "etag": "e2", "id": "55b648a9-0391-42d0-b65b-447aa9e1d3a3", "last_synced_at": "2026-12-02T22:12:11.049289+01:00", "location": "Tandartspraktijk Centrum", "recurrence_id": null, "start": "2026-12-02T14:00:00+01:00", "task_id": null, "title": "Dentist", "uid": "61312654-104f-4d72-a4ab-8cf80a9f427f"}
    ], "start": "2026-12-02T00:00:00+01:00", "tasks": [
      {"area_id": "aa74251e-3d6e-424a-994f-fb15ae9fad91", "calendar_uid": null, "completed_at": null, "created_at": "2026-12-02T22:12:11+01:00", "description": null, "due_date": null, "estimated_minutes": 60, "id": "d3b920b8-7f46-4ba2-bb75-c626e3e48dac", "important": false, "quadrant": "eliminate", "scheduled_end": "2026-12-02T17:00:00+01:00", "scheduled_start": "2026-12-02T16:00:00+01:00", "source": "manual", "source_ref": null, "status": "scheduled", "tags": [], "title": "Write report draft", "updated_at": "2026-12-02T22:12:11+01:00", "urgent": false}
    ]}, "error": null}
    """

    static let account = """
    {"data": {"caldav_url": "https://caldav.local.test", "calendar_urls": ["https://caldav.local.test/cal/home/", "https://caldav.local.test/cal/uni/"], "enabled": true, "id": "e6c1817e-fc90-406b-9335-416d0b67ff1b", "known_calendars": [{"name": "Home", "url": "https://caldav.local.test/cal/home/"}, {"name": "Uni", "url": "https://caldav.local.test/cal/uni/"}, {"name": "Holidays", "url": "https://caldav.local.test/cal/holidays/"}], "last_sync_error": null, "last_synced_at": "2026-12-02T22:12:11.049289+01:00", "name": "iCloud", "secret_ref": "LOCAL_FAKE", "username": "local@test", "write_calendar_url": "https://caldav.local.test/cal/home/"}, "error": null}
    """

    static let sync = """
    {"data": {"account": null, "message": "no calendar account configured (ICLOUD_USERNAME unset)", "ok": true}, "error": null}
    """

    private func decode<T: Decodable>(_ json: String, status: Int = 200) throws -> T {
        try API.unwrap(Data(json.utf8), status: status, decoder: API.makeDecoder())
    }

    @Test func `decodes a day of events and scheduled tasks`() throws {
        let range: AgendaRange = try decode(Self.day)
        #expect(range.events.count == 3)
        #expect(range.tasks.count == 1)
        let birthday = range.events[0]
        #expect(birthday.allDay)
        #expect(birthday.location == nil)
        #expect(!birthday.isRecurring)
        let lecture = range.events[1]
        #expect(lecture.isRecurring)
        #expect(lecture.calendarUrl == "https://caldav.local.test/cal/uni/")
        #expect(APIDate.time(lecture.start) == "11:00")
        #expect(range.events[2].description == "Bring the insurance card.")
        #expect(range.tasks[0].estimatedMinutes == 60)
        #expect(APIDate.time(range.tasks[0].scheduledStart) == "16:00")
    }

    @Test func `a day lists all-day items first, then by time, with kinds`() throws {
        let range: AgendaRange = try decode(Self.day)
        let day = try #require(Day("2026-12-02"))
        let items = AgendaFormat.items(on: day, events: range.events, tasks: range.tasks)
        #expect(items.map(\.title) == ["Mum's birthday", "Statistics lecture", "Dentist", "Write report draft"])
        #expect(items.map(\.isAllDay) == [true, false, false, false])
        #expect(items[1].kind == .recurring)
        #expect(items[2].kind == .event)
        #expect(items[3].kind == .task)
        #expect(items[0].timeLines.top == "all-day")
        #expect(items[2].timeLines.top == "14:00")
        #expect(items[2].timeLines.bottom == "14:45")
        #expect(items[2].meta == "Tandartspraktijk Centrum")
        #expect(items[1].meta == "Ruppert 042 · Repeats")
        // The all-day event does not spill into the next day: its end is exclusive.
        #expect(AgendaFormat.items(on: day.adding(days: 1), events: range.events, tasks: range.tasks).isEmpty)
    }

    @Test func `a task with its own iCloud event is listed once`() throws {
        var range: AgendaRange = try decode(Self.day)
        range.events[2].taskId = range.tasks[0].id
        let day = try #require(Day("2026-12-02"))
        let items = AgendaFormat.items(on: day, events: range.events, tasks: range.tasks)
        #expect(items.count == 3)
        #expect(items.last?.kind == .linked)
    }

    @Test func `an event past midnight shows on both days`() throws {
        var range: AgendaRange = try decode(Self.day)
        let start = try #require(APIDate.parse("2026-12-02T22:00:00+01:00"))
        let end = try #require(APIDate.parse("2026-12-03T02:00:00+01:00"))
        range.events = [AgendaEvent(id: "x", title: "Night train", start: start, end: end, allDay: false, location: nil, description: nil, calendarUrl: "c", recurrenceId: nil, taskId: nil, lastSyncedAt: nil)]
        let first = try #require(Day("2026-12-02"))
        let tonight = AgendaFormat.items(on: first, events: range.events, tasks: [])
        #expect(tonight.first?.timeLines.top == "22:00")
        #expect(tonight.first?.timeLines.bottom == "to Thu")
        let morning = AgendaFormat.items(on: first.adding(days: 1), events: range.events, tasks: [])
        #expect(morning.first?.timeLines.top == "until")
        #expect(morning.first?.timeLines.bottom == "02:00")
        #expect(AgendaFormat.whenLines(start: start, end: end, allDay: false) == ["from 22:00 Wed 2 Dec", "to 02:00 Thu 3 Dec"])
    }

    @Test func `when lines read like Calendar`() throws {
        let range: AgendaRange = try decode(Self.day)
        let dentist = range.events[2]
        #expect(AgendaFormat.whenLines(start: dentist.start, end: dentist.end, allDay: false) == ["Wednesday 2 December 2026", "from 14:00 to 14:45"])
        let birthday = range.events[0]
        #expect(AgendaFormat.whenLines(start: birthday.start, end: birthday.end, allDay: true) == ["Wednesday 2 December 2026", "all-day"])
        #expect(AgendaFormat.duration(45 * 60) == "45 min")
        #expect(AgendaFormat.duration(105 * 60) == "1 hr 45 min")
    }

    @Test func `the account decodes, null means no account`() throws {
        let account: AgendaAccount = try decode(Self.account)
        #expect(account.selectedCalendars.map(\.name) == ["Home", "Uni"])
        #expect(account.calendarName("https://caldav.local.test/cal/uni/") == "Uni")
        #expect(account.writeCalendarUrl == "https://caldav.local.test/cal/home/")
        let today = try #require(Day("2026-12-02"))
        #expect(AgendaFormat.syncStatus(account, today: today) == "Synced 22:12")
        #expect(AgendaFormat.syncStatus(account, today: today.adding(days: 1)) == "Synced yesterday 22:12")
        #expect(AgendaFormat.syncStatus(nil, today: today) == "No calendar connected")

        let none: AgendaAccount? = try API.unwrapOptional(Data(#"{"data": null, "error": null}"#.utf8), status: 200, decoder: API.makeDecoder())
        #expect(none == nil)
        let result: AgendaSyncResult = try decode(Self.sync)
        #expect(result.ok)
        #expect(result.account == nil)
    }

    @Test func `recurring and no-account answers get a plain message`() {
        let recurring = #"{"data": null, "error": {"code": "recurring_not_editable", "message": "Occurrences of recurring events can only be edited on the phone in v1"}}"#
        do {
            let _: AgendaEvent = try decode(recurring, status: 409)
            Issue.record("expected an error")
        } catch {
            #expect(error as? APIError == .server(code: "recurring_not_editable", message: "Occurrences of recurring events can only be edited on the phone in v1", status: 409))
            #expect(AgendaFormat.message(for: error).hasPrefix("This is one occurrence of a repeating event."))
        }
        let none = APIError.server(code: "calendar_not_configured", message: "No enabled calendar account.", status: 409)
        #expect(AgendaFormat.message(for: none) == "No calendar is connected, so Pozzy cannot write to iCloud. No enabled calendar account.")
    }

    @Test func `the event body sends cleared fields as null and the calendar only when set`() throws {
        let start = try #require(APIDate.parse("2026-12-04T10:00:00+01:00"))
        let body = AgendaEventBody(title: "Coffee", start: start, end: start.addingTimeInterval(1800), allDay: false, location: nil, description: "x", calendarUrl: nil)
        let json = try #require(String(data: API.makeEncoder().encode(body), encoding: .utf8))
        #expect(json.contains(#""location":null"#))
        #expect(json.contains(#""all_day":false"#))
        #expect(json.contains(#""start":"2026-12-04T10:00:00+01:00""#))
        #expect(!json.contains("calendar_url"))
    }
}
