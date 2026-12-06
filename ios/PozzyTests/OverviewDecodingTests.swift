import Foundation
import Testing
@testable import Pozzy

/// Decoding of the Overview widgets, from real responses of the local API (seeded SQLite stack,
/// 2026-12-02), and the formatting the widgets use.
struct OverviewDecodingTests {
    private func decode<T: Decodable>(_ json: String, as type: T.Type = T.self) throws -> T {
        try API.unwrap(Data(json.utf8), status: 200, decoder: API.makeDecoder())
    }

    @Test func `decodes the three do's`() throws {
        let dos: [OverviewDo] = try decode(OverviewFixtures.dos)
        #expect(dos.map(\.title) == ["Finish the Overview screen", "Call the landlord about the heating"])
        #expect(dos.allSatisfy { !$0.done && $0.rollCount == 0 && !$0.warning })
    }

    @Test func `today's agenda lists all-day first, then by start`() throws {
        let agenda: OverviewAgenda = try decode(OverviewFixtures.events)
        let items = agenda.overviewItems
        #expect(items.first?.title == "Sinterklaas prep")
        #expect(items.first?.allDay == true)
        #expect(items.dropFirst().map(\.title) == ["Lecture Data Structures", "Lunch with Sanne", "Standup Alpaca"])
        #expect(items[1].location == "Science Park C1.112")
        #expect(items.allSatisfy { $0.kind == .event })
        #expect(APIDate.time(try #require(items[1].start)) == "09:00")
    }

    @Test func `a scheduled task joins the agenda unless an event links it`() throws {
        let start = "2026-12-02T14:00:00+01:00"
        let json = """
        {"data": {"events": [{"id": "e1", "title": "Linked", "start": "2026-12-02T10:00:00+01:00", "end": "2026-12-02T11:00:00+01:00",
          "all_day": false, "location": null, "task_id": "t1"}],
          "tasks": [{"id": "t1", "title": "Linked", "scheduled_start": "2026-12-02T10:00:00+01:00", "scheduled_end": "2026-12-02T11:00:00+01:00"},
                    {"id": "t2", "title": "Write report", "scheduled_start": "\(start)", "scheduled_end": "2026-12-02T15:00:00+01:00"}]}, "error": null}
        """
        let agenda: OverviewAgenda = try decode(json)
        #expect(agenda.overviewItems.map(\.kind) == [.linked, .task])
        #expect(agenda.overviewItems.last?.title == "Write report")
    }

    @Test func `decodes the briefing with its notes and proposals`() throws {
        let briefing: OverviewBriefing = try decode(OverviewFixtures.briefing)
        #expect(briefing.source == "deterministic")
        #expect(briefing.date == Day("2026-12-02"))
        #expect(briefing.text.hasPrefix("Wednesday 2026-12-02."))
        #expect(briefing.notes.count == 2)
        let last = try #require(briefing.notes.last)
        #expect(last.actions.map(\.label) == ["Add do: Pack for Utrecht", "Drop task: Renew library books"])
        #expect(last.actions.map(\.index) == [0, 1])
        #expect(last.actions.allSatisfy { !$0.applied })
    }

    @Test func `no briefing yet decodes as nil`() throws {
        let briefing: OverviewBriefing? = try API.unwrapOptional(Data(#"{"data": null, "error": null}"#.utf8), status: 200, decoder: API.makeDecoder())
        #expect(briefing == nil)
    }

    @Test func `decodes tasks due today or overdue`() throws {
        let tasks: [OverviewTask] = try decode(OverviewFixtures.tasks)
        #expect(tasks.first?.title == "Submit expense report")
        #expect(tasks.first?.dueDate == Day("2026-11-29"))
        #expect(tasks.allSatisfy { ($0.dueDate ?? Day(year: 2100, month: 1, day: 1)) <= Day(year: 2026, month: 12, day: 2) })
    }

    @Test func `habits today: yes or no habits due today and every count habit`() throws {
        let week: OverviewHabitWeek = try decode(OverviewFixtures.week)
        #expect(week.today == Day("2026-12-02"))
        let shown = week.trackers.filter { $0.overviewShows(today: week.today) }.map(\.name)
        #expect(shown == ["Gym", "Run"])
        let run = try #require(week.trackers.first { $0.name == "Run" })
        #expect(run.overviewIsCount)
        #expect(run.targetValue == 3)
    }

    @Test func `a tick answers the refreshed row`() throws {
        let entry: OverviewHabitEntry = try decode(OverviewFixtures.tick)
        #expect(entry.row.name == "Run")
        #expect(entry.row.overviewTickMessage(today: try #require(Day("2026-12-02"))) == "Run: \(OverviewFormat.number(entry.row.weekTotal)) of 3 this week")
    }

    @Test func `decodes hours and the suggestions to confirm`() throws {
        let hours: OverviewHours = try decode(OverviewFixtures.hours)
        #expect(hours.totalMinutes == 690)
        let work = try #require(hours.areas.first { $0.area == "Work" })
        #expect(work.minutes == 540)
        #expect(work.targetMinutes == 960)
        #expect(hours.areas.last?.areaId == nil)
        let suggestions: OverviewHourSuggestions = try decode(OverviewFixtures.suggestions)
        #expect(!suggestions.items.isEmpty)
        #expect(suggestions.totalMinutes == suggestions.items.reduce(0) { $0 + $1.minutes })
    }

    @Test func `decodes the top emails with their account`() throws {
        let emails: [OverviewEmail] = try decode(OverviewFixtures.mail)
        #expect(emails.count == 2)
        let first = try #require(emails.first)
        #expect(first.account?.color != nil)
        #expect((1...4).contains(first.priority))
        #expect(first.gmailUrl?.hasPrefix("https://mail.google.com/") == true)
    }

    @Test func `decodes goals and the deadlines ahead`() throws {
        let goals: OverviewGoals = try decode(OverviewFixtures.goals)
        #expect(goals.weekStart == Day("2026-11-30"))
        let sessions = try #require(goals.goals.first { $0.title == "Study sessions" })
        #expect(sessions.targetValue == 4)
        #expect(sessions.currentValue == 1)
        let upcoming: OverviewUpcoming = try decode(OverviewFixtures.upcoming)
        #expect(upcoming.deadlines.map(\.title) == ["Assignment 4: AVL trees", "Midterm exam"])
        #expect(upcoming.deadlines.first?.courseCode == "DS")
        #expect(upcoming.applicationSteps.first?.nextStepDate == Day("2026-12-08"))
        #expect(OverviewFormat.dayTime(upcoming.deadlines[0].dueAt, today: upcoming.today) == "Fri 23:59")
    }

    @Test func `decodes AI spend`() throws {
        let spend: OverviewSpend = try decode(OverviewFixtures.spend)
        #expect(spend.last7Days.count == 7)
        #expect(spend.budgetUsd == 10)
        #expect(spend.month.byFeature.contains { $0.feature == "scheduling" && $0.failed == 1 })
    }

    @Test func `formats for the widgets`() throws {
        let day = try #require(Day("2026-12-02"))
        #expect(OverviewFormat.dateline(day) == "Wednesday 2 December · Week 49")
        #expect(OverviewFormat.hours(690) == "11.5h")
        #expect(OverviewFormat.hours(960) == "16h")
        #expect(OverviewFormat.usd(0.04741) == "$0.05")
        #expect(OverviewFormat.usd(0.0011) == "$0.001")
        #expect(OverviewFormat.usd(10) == "$10.00")
        #expect(OverviewFormat.relativeDay(day.adding(days: 1), today: day) == "Tomorrow")
        #expect(OverviewFormat.relativeDay(day.adding(days: -3), today: day) == "Sun 29 Nov")
        #expect(OverviewFormat.accountName(email: "wout.altepost@gmail.com", label: "Personal") == "wout.altepost")
        #expect(OverviewFormat.accountName(email: "w.altepost@student.uva.nl", label: nil) == "w.altepost@student.uva")
        #expect(OverviewFormat.featureName("classify_emails") == "Email classification")
        #expect(OverviewFormat.featureName("something_new") == "Something new")
    }
}

private enum OverviewFixtures {
    static let dos = #"""
{"data": [{"date": "2026-12-02", "done": false, "id": "3dd52cef-137e-4407-a8d6-e922d54f4800", "position": 1, "roll_count": 0, "rolled_from_date": null, "task_id": null, "title": "Finish the Overview screen", "warning": false}, {"date": "2026-12-02", "done": false, "id": "27aeaba5-f018-4fea-90ce-b70a75cac839", "position": 2, "roll_count": 0, "rolled_from_date": null, "task_id": null, "title": "Call the landlord about the heating", "warning": false}], "error": null}
"""#

    static let events = #"""
{"data": {"end": "2026-12-03T00:00:00+01:00", "events": [{"account_id": "ac34d0b8-7a70-4941-afbf-fa0d0ddb3307", "all_day": true, "calendar_url": "https://caldav.icloud.com/1234/calendars/home/", "description": null, "end": "2026-12-03T00:00:00+01:00", "etag": null, "id": "6b207167-3d51-42a2-98ac-7fc6cb52be37", "last_synced_at": null, "location": null, "recurrence_id": null, "start": "2026-12-02T00:00:00+01:00", "task_id": null, "title": "Sinterklaas prep", "uid": "ev-0"}, {"account_id": "ac34d0b8-7a70-4941-afbf-fa0d0ddb3307", "all_day": false, "calendar_url": "https://caldav.icloud.com/1234/calendars/university/", "description": null, "end": "2026-12-02T10:45:00+01:00", "etag": null, "id": "4fb1a12d-7ad6-469d-84c4-463fd9282f27", "last_synced_at": null, "location": "Science Park C1.112", "recurrence_id": null, "start": "2026-12-02T09:00:00+01:00", "task_id": null, "title": "Lecture Data Structures", "uid": "ev-1"}, {"account_id": "ac34d0b8-7a70-4941-afbf-fa0d0ddb3307", "all_day": false, "calendar_url": "https://caldav.icloud.com/1234/calendars/home/", "description": null, "end": "2026-12-02T13:30:00+01:00", "etag": null, "id": "64ad6320-62ad-4073-ae20-52a98d092332", "last_synced_at": null, "location": "De Pijp", "recurrence_id": null, "start": "2026-12-02T12:30:00+01:00", "task_id": null, "title": "Lunch with Sanne", "uid": "ev-2"}, {"account_id": "ac34d0b8-7a70-4941-afbf-fa0d0ddb3307", "all_day": false, "calendar_url": "https://caldav.icloud.com/1234/calendars/home/", "description": null, "end": "2026-12-02T16:15:00+01:00", "etag": null, "id": "7d5dcb53-7106-416d-8aa7-3df04612217a", "last_synced_at": null, "location": null, "recurrence_id": null, "start": "2026-12-02T16:00:00+01:00", "task_id": null, "title": "Standup Alpaca", "uid": "ev-3"}], "start": "2026-12-02T00:00:00+01:00", "tasks": []}, "error": null}
"""#

    static let briefing = #"""
{"data": {"date": "2026-12-02", "generated_at": "2026-12-02T22:26:33.465289+01:00", "id": "7da27cfe-6e56-42c2-9fdc-232a8884ca0e", "model": null, "notes": [{"actions": [], "at": "2026-12-02T21:26:33.465046+00:00", "reply": "Noted. AI is off or unavailable, so the briefing was not rewritten; the note is kept for the next one.", "source": "deterministic", "text": "I am off on Friday"}, {"actions": [{"applied": false, "index": 0, "label": "Add do: Pack for Utrecht", "reason": "You asked for it", "title": "Pack for Utrecht", "type": "add_do"}, {"applied": false, "index": 1, "label": "Drop task: Renew library books", "reason": "The library is closed", "task_id": "bf9dc32d-5be1-498d-9623-26d9a9fb0759", "type": "drop_task"}], "at": "2026-12-02T21:26:45.801205+00:00", "reply": "Got it. I moved the library errand out of today's focus and suggest a do for packing.", "source": "claude", "text": "The library is closed today, and add a do to pack for Utrecht."}], "source": "deterministic", "text": "Wednesday 2026-12-02.\n\nCalendar: all day Sinterklaas prep; 09:00 Lecture Data Structures; 12:30 Lunch with Sanne; 16:00 Standup Alpaca.\n\nThree do's: Finish the Overview screen; Call the landlord about the heating.\n\nOverdue: Submit expense report.\n\nDue today: Renew library books, Book train tickets to Utrecht for the weekend.\n\nDeadlines this week: Assignment 4: AVL trees (2026-12-04).\n\nApplications: Mollie Technical interview 2026-12-08.\n\nHabits open: Gym, Meditate, Water, Deep work, Run, Duolingo.\n\nHours this week: Study 2.5/12.0h, Work 9.0/16.0h.\n\nYour note: I am off on Friday"}, "error": null}
"""#

    static let tasks = #"""
{"data": [{"area_id": "990991fe-7c7e-48d2-adc5-0fbfbc8a402f", "calendar_uid": null, "completed_at": null, "created_at": "2026-12-02T22:13:56+01:00", "description": null, "due_date": "2026-11-29", "estimated_minutes": null, "id": "761a92dc-1186-48bb-8e58-ae7dd5ff11ea", "important": true, "quadrant": "do", "scheduled_end": null, "scheduled_start": null, "source": "manual", "source_ref": null, "status": "todo", "tags": [], "title": "Submit expense report", "updated_at": "2026-12-02T22:13:56+01:00", "urgent": true}, {"area_id": "7e7600fc-2210-4530-aa44-b69a79011601", "calendar_uid": null, "completed_at": null, "created_at": "2026-12-02T22:13:56+01:00", "description": null, "due_date": "2026-12-02", "estimated_minutes": null, "id": "bf9dc32d-5be1-498d-9623-26d9a9fb0759", "important": false, "quadrant": "eliminate", "scheduled_end": null, "scheduled_start": null, "source": "manual", "source_ref": null, "status": "todo", "tags": [], "title": "Renew library books", "updated_at": "2026-12-02T22:13:56+01:00", "urgent": false}, {"area_id": "9492afac-7e7e-43cd-9850-d90cc9dbc8a4", "calendar_uid": null, "completed_at": null, "created_at": "2026-12-02T22:13:56+01:00", "description": null, "due_date": "2026-12-02", "estimated_minutes": null, "id": "8062b3d3-5017-4c7e-9eb9-daac37541a73", "important": false, "quadrant": "eliminate", "scheduled_end": null, "scheduled_start": null, "source": "manual", "source_ref": null, "status": "todo", "tags": [], "title": "Book train tickets to Utrecht for the weekend", "updated_at": "2026-12-02T22:13:56+01:00", "urgent": false}], "error": null}
"""#

    static let week = #"""
{"data": {"today": "2026-12-02", "trackers": [{"active": true, "area_color": "#d97706", "area_id": "e2754957-9b9e-4791-a266-a4aee78bc31d", "area_name": "Health", "best_streak": 15, "completion": 0.5, "created_at": "2026-12-02T21:12:41", "days": [{"date": "2026-11-30", "due": true, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-01", "due": false, "met": true, "note": null, "status": "done", "value": 1.0}, {"date": "2026-12-02", "due": true, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-03", "due": false, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-04", "due": true, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-05", "due": false, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-06", "due": false, "met": false, "note": null, "status": null, "value": null}], "icon": "barbell", "id": "0af38ed0-2487-4c43-a6d8-4fc4d67e0ff3", "name": "Gym", "next_due": "2026-12-02", "reminder_time": null, "schedule": "weekdays", "schedule_days": 21, "schedule_n": null, "sort_order": 0, "streak": 1, "target_period": "day", "target_value": 1.0, "type": "daily_bool", "unit": null, "week_met": null, "week_total": 1.0}, {"active": true, "area_color": "#d97706", "area_id": "e2754957-9b9e-4791-a266-a4aee78bc31d", "area_name": "Health", "best_streak": 4, "completion": 0.0, "created_at": "2026-12-02T21:12:41", "days": [{"date": "2026-11-30", "due": true, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-01", "due": true, "met": false, "note": null, "status": "done", "value": 1.0}, {"date": "2026-12-02", "due": true, "met": false, "note": null, "status": "done", "value": 1.5}, {"date": "2026-12-03", "due": true, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-04", "due": true, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-05", "due": true, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-06", "due": true, "met": false, "note": null, "status": null, "value": null}], "icon": "drop", "id": "85dc2f24-34f4-457e-91ac-623e970f3cb8", "name": "Water", "next_due": "2026-12-02", "reminder_time": null, "schedule": "daily", "schedule_days": null, "schedule_n": null, "sort_order": 3, "streak": 0, "target_period": "day", "target_value": 2.0, "type": "numeric", "unit": "L", "week_met": null, "week_total": 2.5}, {"active": true, "area_color": "#d97706", "area_id": "e2754957-9b9e-4791-a266-a4aee78bc31d", "area_name": "Health", "best_streak": 1, "completion": 0.333, "created_at": "2026-12-02T21:12:41", "days": [{"date": "2026-11-30", "due": true, "met": true, "note": null, "status": "done", "value": 1.0}, {"date": "2026-12-01", "due": true, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-02", "due": true, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-03", "due": true, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-04", "due": true, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-05", "due": true, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-06", "due": true, "met": false, "note": null, "status": null, "value": null}], "icon": "run", "id": "845aff56-02ad-42d8-ae11-e961a5cffe24", "name": "Run", "next_due": null, "reminder_time": null, "schedule": "daily", "schedule_days": null, "schedule_n": null, "sort_order": 5, "streak": 1, "target_period": "week", "target_value": 3.0, "type": "weekly_count", "unit": null, "week_met": false, "week_total": 1.0}], "week_end": "2026-12-06", "week_start": "2026-11-30"}, "error": null}
"""#

    static let tick = #"""
{"data": {"date": "2026-12-02", "id": "7d72b5de-41de-4b2c-b4d6-32f4f875cf30", "note": null, "row": {"active": true, "area_color": "#d97706", "area_id": "e2754957-9b9e-4791-a266-a4aee78bc31d", "area_name": "Health", "best_streak": 1, "completion": 0.667, "created_at": "2026-12-02T21:12:41", "days": [{"date": "2026-11-30", "due": true, "met": true, "note": null, "status": "done", "value": 1.0}, {"date": "2026-12-01", "due": true, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-02", "due": true, "met": true, "note": null, "status": "done", "value": 1.0}, {"date": "2026-12-03", "due": true, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-04", "due": true, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-05", "due": true, "met": false, "note": null, "status": null, "value": null}, {"date": "2026-12-06", "due": true, "met": false, "note": null, "status": null, "value": null}], "icon": "run", "id": "845aff56-02ad-42d8-ae11-e961a5cffe24", "name": "Run", "next_due": null, "reminder_time": null, "schedule": "daily", "schedule_days": null, "schedule_n": null, "sort_order": 5, "streak": 1, "target_period": "week", "target_value": 3.0, "type": "weekly_count", "unit": null, "week_met": false, "week_total": 2.0}, "status": "done", "tracker_id": "845aff56-02ad-42d8-ae11-e961a5cffe24", "value": 1.0}, "error": null}
"""#

    static let hours = #"""
{"data": {"areas": [{"area": "Study", "area_id": "7e7600fc-2210-4530-aa44-b69a79011601", "color": "#2563eb", "minutes": 150, "target_minutes": 720}, {"area": "Work", "area_id": "990991fe-7c7e-48d2-adc5-0fbfbc8a402f", "color": "#dc2626", "minutes": 540, "target_minutes": 960}, {"area": "Personal", "area_id": "9492afac-7e7e-43cd-9850-d90cc9dbc8a4", "color": "#059669", "minutes": 0, "target_minutes": null}, {"area": "Health", "area_id": "e2754957-9b9e-4791-a266-a4aee78bc31d", "color": "#d97706", "minutes": 0, "target_minutes": null}, {"area": "Unassigned", "area_id": null, "color": "#9ca3af", "minutes": 0, "target_minutes": null}], "per_day": {"2026-11-30": 240, "2026-12-01": 450}, "total_minutes": 690, "week_end": "2026-12-06", "week_start": "2026-11-30"}, "error": null}
"""#

    static let suggestions = #"""
{"data": {"from": "2026-11-25", "items": [{"area_id": null, "area_name": null, "calendar_url": "https://caldav.icloud.com/1234/calendars/home/", "date": "2026-12-02", "end": "2026-12-02T16:15:00+01:00", "kind": "event", "location": null, "minutes": 15, "ref": "event:ev-3|", "start": "2026-12-02T16:00:00+01:00", "task_id": null, "title": "Standup Alpaca"}, {"area_id": null, "area_name": null, "calendar_url": "https://caldav.icloud.com/1234/calendars/home/", "date": "2026-12-02", "end": "2026-12-02T13:30:00+01:00", "kind": "event", "location": "De Pijp", "minutes": 60, "ref": "event:ev-2|", "start": "2026-12-02T12:30:00+01:00", "task_id": null, "title": "Lunch with Sanne"}, {"area_id": null, "area_name": null, "calendar_url": "https://caldav.icloud.com/1234/calendars/university/", "date": "2026-12-02", "end": "2026-12-02T10:45:00+01:00", "kind": "event", "location": "Science Park C1.112", "minutes": 105, "ref": "event:ev-1|", "start": "2026-12-02T09:00:00+01:00", "task_id": null, "title": "Lecture Data Structures"}], "per_area": [{"area": "Unassigned", "minutes": 180}], "to": "2026-12-02", "total_minutes": 180}, "error": null}
"""#

    static let mail = #"""
{"data": [{"account": {"color": "#2563eb", "email": "wout.altepost@gmail.com", "id": "d94eebf8-204a-4e5d-a948-15c505f10e13", "label": "Personal"}, "account_id": "d94eebf8-204a-4e5d-a948-15c505f10e13", "area_id": "9492afac-7e7e-43cd-9850-d90cc9dbc8a4", "category": "finance", "classified_at": "2026-12-02T22:14:09.341864+01:00", "classifier": "rules", "created_at": "2026-12-02T22:13:40+01:00", "date": "2026-12-02T22:13:40.973178+01:00", "from_email": "x0@example.com", "from_name": "Belastingdienst", "gmail_url": "https://mail.google.com/mail/u/wout.altepost%40gmail.com/#search/rfc822msgid:m0%40x", "handled": false, "handled_at": null, "has_attachments": false, "id": "dba61774-3826-45f3-a1ad-fb437044b88d", "labels": [], "message_id": "<m0@x>", "needs_reply": false, "overrides": {"area_id": null, "category": null, "priority": null}, "priority": 3, "raw": {"area_id": "9492afac-7e7e-43cd-9850-d90cc9dbc8a4", "category": "finance", "priority": 3}, "subject": "Your provisional assessment 2027 is ready", "summary": "Your provisional assessment 2027 is ready", "to_addrs": [], "uid": 100}, {"account": {"color": "#dc2626", "email": "wout@alpacaai.nl", "id": "2ad71266-4c33-499b-9f71-ad9bf876194e", "label": "Work"}, "account_id": "2ad71266-4c33-499b-9f71-ad9bf876194e", "area_id": "990991fe-7c7e-48d2-adc5-0fbfbc8a402f", "category": "client", "classified_at": "2026-12-02T22:14:09.341864+01:00", "classifier": "rules", "created_at": "2026-12-02T22:13:40+01:00", "date": "2026-12-02T19:13:40.973261+01:00", "from_email": "x1@example.com", "from_name": "Joost de Vries", "gmail_url": "https://mail.google.com/mail/u/wout%40alpacaai.nl/#search/rfc822msgid:m1%40x", "handled": false, "handled_at": null, "has_attachments": false, "id": "8344f164-212b-4f99-bd54-d690b72c9dbd", "labels": [], "message_id": "<m1@x>", "needs_reply": false, "overrides": {"area_id": null, "category": null, "priority": null}, "priority": 3, "raw": {"area_id": "990991fe-7c7e-48d2-adc5-0fbfbc8a402f", "category": "client", "priority": 3}, "subject": "Re: contract renewal Q1, can you confirm the numbers before Friday?", "summary": "Re: contract renewal Q1, can you confirm the numbers before Friday?", "to_addrs": [], "uid": 101}], "error": null}
"""#

    static let goals = #"""
{"data": {"goals": [{"area_id": "990991fe-7c7e-48d2-adc5-0fbfbc8a402f", "current_value": 0.0, "done": false, "id": "b6acd87e-3e72-444c-a73c-c8c84fed7554", "notes": null, "progress": null, "target_value": null, "title": "Ship the iOS Overview", "week_start": "2026-11-30"}, {"area_id": "7e7600fc-2210-4530-aa44-b69a79011601", "current_value": 1.0, "done": false, "id": "b800a27d-d6bc-456d-96b9-27c548b47612", "notes": null, "progress": 0.25, "target_value": 4.0, "title": "Study sessions", "week_start": "2026-11-30"}, {"area_id": "9492afac-7e7e-43cd-9850-d90cc9dbc8a4", "current_value": 0.0, "done": true, "id": "bd7ea547-7af0-4022-b214-59de5f588a4b", "notes": null, "progress": 1.0, "target_value": null, "title": "Call grandma", "week_start": "2026-11-30"}], "week_start": "2026-11-30"}, "error": null}
"""#

    static let upcoming = #"""
{"data": {"application_steps": [{"applied_at": null, "company": "Mollie", "id": "ea185e61-7a6d-4e9f-bbed-73c9872e3995", "link": null, "next_step": "Technical interview", "next_step_date": "2026-12-08", "notes": null, "role": "Backend intern", "status": "interview"}], "deadlines": [{"course_code": "DS", "course_id": "73645d8c-9162-4f2a-8a9a-56dfd4ae22a8", "course_name": "Data Structures", "done": false, "due_at": "2026-12-04T23:59:00+01:00", "id": "9bc5fa65-54e8-4bc2-9c5a-d8f07f0e0a88", "task_id": "a7843b7d-0f44-40a8-8cca-ac2c4f2edb24", "title": "Assignment 4: AVL trees", "type": "assignment"}, {"course_code": "DS", "course_id": "73645d8c-9162-4f2a-8a9a-56dfd4ae22a8", "course_name": "Data Structures", "done": false, "due_at": "2026-12-11T09:00:00+01:00", "id": "3ecaebb3-2ec1-4ae7-8d00-a3da8d390618", "task_id": "0ec04048-5734-4f9f-a7b5-4c520f7410da", "title": "Midterm exam", "type": "exam"}], "horizon": "2026-12-16", "today": "2026-12-02"}, "error": null}
"""#

    static let spend = #"""
{"data": {"budget_usd": 10, "last_7_days": [{"calls": 0, "cost": 0.0, "date": "2026-11-26"}, {"calls": 0, "cost": 0.0, "date": "2026-11-27"}, {"calls": 1, "cost": 0.0011, "date": "2026-11-28"}, {"calls": 1, "cost": 0.082, "date": "2026-11-29"}, {"calls": 1, "cost": 0.0039, "date": "2026-11-30"}, {"calls": 1, "cost": 0.012, "date": "2026-12-01"}, {"calls": 4, "cost": 0.03541, "date": "2026-12-02"}], "month": {"by_feature": [{"calls": 1, "cost": 0.0312, "failed": 0, "feature": "briefing", "input_tokens": 1500, "output_tokens": 240}, {"calls": 1, "cost": 0.012, "failed": 1, "feature": "scheduling", "input_tokens": 1800, "output_tokens": 280}, {"calls": 1, "cost": 0.00421, "failed": 0, "feature": "mail_classify", "input_tokens": 1200, "output_tokens": 200}, {"calls": 1, "cost": 0.0, "failed": 1, "feature": "classify_emails", "input_tokens": 0, "output_tokens": 0}, {"calls": 1, "cost": 0.0, "failed": 1, "feature": "daily_briefing", "input_tokens": 0, "output_tokens": 0}], "by_model": [{"calls": 3, "cost": 0.0432, "model": "claude-sonnet-4-5"}, {"calls": 2, "cost": 0.00421, "model": "claude-haiku-4-5"}], "calls": 5, "cost": 0.04741, "failed": 3, "from": "2026-12-01", "to": "2026-12-02"}, "recent": [{"cost": 0.0, "created_at": "2026-12-02T22:14:09+01:00", "error": "ClaudeCallError: ANTHROPIC_API_KEY is not set", "feature": "classify_emails", "id": "99d32246-896a-41f1-a5fa-eb820a485446", "input_tokens": 0, "model": "claude-haiku-4-5", "ok": false, "output_tokens": 0}, {"cost": 0.0, "created_at": "2026-12-02T22:13:57+01:00", "error": "ClaudeCallError: ANTHROPIC_API_KEY is not set", "feature": "daily_briefing", "id": "50736795-af41-408c-8c1f-6081aa065620", "input_tokens": 0, "model": "claude-sonnet-4-5", "ok": false, "output_tokens": 0}, {"cost": 0.00421, "created_at": "2026-12-02T21:13:40.973410+01:00", "error": null, "feature": "mail_classify", "id": "fe1a3049-a57c-4364-9d5a-6013c61076b5", "input_tokens": 1200, "model": "claude-haiku-4-5", "ok": true, "output_tokens": 200}, {"cost": 0.0312, "created_at": "2026-12-02T16:13:40.973452+01:00", "error": null, "feature": "briefing", "id": "87d2636a-1a36-4ec9-8174-315459a6acf4", "input_tokens": 1500, "model": "claude-sonnet-4-5", "ok": true, "output_tokens": 240}, {"cost": 0.012, "created_at": "2026-12-01T20:13:40.973473+01:00", "error": "overloaded_error: Overloaded", "feature": "scheduling", "id": "aefb4a87-8b0e-4e39-81ce-9536a054b97e", "input_tokens": 1800, "model": "claude-sonnet-4-5", "ok": false, "output_tokens": 280}, {"cost": 0.0039, "created_at": "2026-11-30T20:13:40.973493+01:00", "error": null, "feature": "mail_classify", "id": "bfa7301c-4a4d-47fd-a1dd-0f59be373953", "input_tokens": 2100, "model": "claude-haiku-4-5", "ok": true, "output_tokens": 320}, {"cost": 0.082, "created_at": "2026-11-29T19:13:40.973510+01:00", "error": null, "feature": "weekly_review", "id": "c51bab77-335d-4549-91fc-0d88530eca34", "input_tokens": 2400, "model": "claude-sonnet-4-5", "ok": true, "output_tokens": 360}, {"cost": 0.0011, "created_at": "2026-11-28T18:13:40.973530+01:00", "error": null, "feature": "capture", "id": "b031a6f4-ae65-4584-ae1d-71de01ccf8db", "input_tokens": 2700, "model": "claude-haiku-4-5", "ok": true, "output_tokens": 400}], "today": "2026-12-02", "today_cost": 0.03541}, "error": null}
"""#
}
