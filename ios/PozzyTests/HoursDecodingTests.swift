import Foundation
import Testing
@testable import Pozzy

/// Fixtures are real answers from the local API, trimmed.
struct HoursDecodingTests {
    static let logs = """
    {"data": [
      {"area_id": null, "created_at": "2026-12-02T22:12:03+01:00", "date": "2026-12-02", "id": "a4042a72-5d96-429d-be24-ab00f017813c", "minutes": 25, "note": null, "source_ref": null, "tags": [], "task_id": null},
      {"area_id": "aa74251e-3d6e-424a-994f-fb15ae9fad91", "created_at": "2026-12-02T22:12:03+01:00", "date": "2026-12-02", "id": "85f53def-cc30-4ac6-a5f6-5594fc1d0d82", "minutes": 150, "note": "iOS app", "source_ref": null, "tags": ["pozzy"], "task_id": null},
      {"area_id": "af8925ed-8e04-4a7b-a8e0-ab25afb3108c", "created_at": "2026-12-02T22:12:03+01:00", "date": "2026-12-01", "id": "3f04ec17-a270-4cf9-bec8-b9041141250b", "minutes": 45, "note": "Gym", "source_ref": "event:abc|", "tags": [], "task_id": null}
    ], "error": null}
    """

    static let week = """
    {"data":{"areas":[{"area":"Study","area_id":"f3cf2414-c2a7-476e-85fe-da3711a9e2e0","color":"#2563eb","minutes":90,"target_minutes":null},{"area":"Work","area_id":"aa74251e-3d6e-424a-994f-fb15ae9fad91","color":"#dc2626","minutes":570,"target_minutes":960},{"area":"Personal","area_id":"fb992b8c-fc9f-4d43-9c58-53355a64a9f7","color":"#059669","minutes":0,"target_minutes":null},{"area":"Health","area_id":"af8925ed-8e04-4a7b-a8e0-ab25afb3108c","color":"#d97706","minutes":45,"target_minutes":null},{"area":"Unassigned","area_id":null,"color":"#9ca3af","minutes":25,"target_minutes":null}],"per_day":{"2026-11-30":270,"2026-12-01":285,"2026-12-02":175},"total_minutes":730,"week_end":"2026-12-06","week_start":"2026-11-30"},"error":null}
    """

    static let emptyWeek = """
    {"data":{"areas":[{"area":"Work","area_id":"aa74251e-3d6e-424a-994f-fb15ae9fad91","color":"#dc2626","minutes":0,"target_minutes":960},{"area":"Unassigned","area_id":null,"color":"#9ca3af","minutes":0,"target_minutes":null}],"per_day":{},"total_minutes":0,"week_end":"2026-12-06","week_start":"2026-11-30"},"error":null}
    """

    static let suggestions = """
    {"data": {"from": "2026-11-25", "items": [
      {"area_id": null, "area_name": null, "calendar_url": "https://caldav.local.test/cal/uni/", "date": "2026-12-02", "end": "2026-12-02T12:45:00+01:00", "kind": "event", "location": "Ruppert 042", "minutes": 105, "ref": "event:local-lecture-weekly|2026-12-02T10:00:00+00:00", "start": "2026-12-02T11:00:00+01:00", "task_id": null, "title": "Statistics lecture"},
      {"area_id": "aa74251e-3d6e-424a-994f-fb15ae9fad91", "area_name": "Work", "calendar_url": null, "date": "2026-12-01", "end": "2026-12-01T16:20:00+01:00", "kind": "task", "location": null, "minutes": 60, "ref": "task:d3b920b8-7f46-4ba2-bb75-c626e3e48dac", "start": null, "task_id": "d3b920b8-7f46-4ba2-bb75-c626e3e48dac", "title": "Write report draft"}
    ], "per_area": [{"area": "Unassigned", "minutes": 105}, {"area": "Work", "minutes": 60}], "to": "2026-12-02", "total_minutes": 165}, "error": null}
    """

    private func decode<T: Decodable>(_ json: String) throws -> T {
        try API.unwrap(Data(json.utf8), status: 200, decoder: API.makeDecoder())
    }

    @Test func `decodes the week's logs`() throws {
        let logs: [HoursLog] = try decode(Self.logs)
        #expect(logs.count == 3)
        #expect(logs[0].areaId == nil)
        #expect(logs[0].note == nil)
        #expect(logs[1].tags == ["pozzy"])
        #expect(logs[1].minutes == 150)
        #expect(logs[2].date == Day("2026-12-01"))
        #expect(logs[2].sourceRef == "event:abc|")
        #expect(logs[2].createdAt != nil)
    }

    @Test func `decodes the week summary with targets and per day minutes`() throws {
        let summary: HoursWeekSummary = try decode(Self.week)
        #expect(summary.weekStart == Day("2026-11-30"))
        #expect(summary.totalMinutes == 730)
        #expect(summary.perDay["2026-12-01"] == 285)
        let work = try #require(summary.areas.first { $0.area == "Work" })
        #expect(work.targetMinutes == 960)
        #expect(HoursFormat.progress(work) == 570.0 / 960.0)
        #expect(summary.areas.last?.areaId == nil)
        #expect(HoursFormat.progress(summary.areas[0]) == nil)

        let empty: HoursWeekSummary = try decode(Self.emptyWeek)
        #expect(empty.perDay.isEmpty)
        #expect(empty.totalMinutes == 0)
    }

    @Test func `decodes suggestions from events and tasks`() throws {
        let suggestions: HoursSuggestions = try decode(Self.suggestions)
        #expect(suggestions.items.count == 2)
        let lecture = suggestions.items[0]
        #expect(lecture.id == "event:local-lecture-weekly|2026-12-02T10:00:00+00:00")
        #expect(HoursFormat.suggestionTime(lecture) == "11:00 to 12:45")
        let task = suggestions.items[1]
        #expect(task.start == nil)
        #expect(HoursFormat.suggestionTime(task) == "Task done")
        #expect(task.acceptItem.note == "Write report draft")
        #expect(task.acceptItem.areaId == "aa74251e-3d6e-424a-994f-fb15ae9fad91")
        #expect(suggestions.perArea.map(\.area) == ["Unassigned", "Work"])
    }

    @Test func `minutes read like the web app`() {
        #expect(HoursFormat.minutes(0) == "0m")
        #expect(HoursFormat.minutes(45) == "45m")
        #expect(HoursFormat.minutes(120) == "2h")
        #expect(HoursFormat.minutes(125) == "2h 05m")
        #expect(HoursFormat.elapsed(249) == "04:09")
        #expect(HoursFormat.elapsed(3849) == "1:04:09")
        #expect(HoursFormat.tags(" pozzy, client,,pozzy ") == ["pozzy", "client"])
    }

    @Test func `week labels`() throws {
        let today = try #require(Day("2026-12-02"))
        #expect(HoursFormat.week(today.monday, today: today) == "This week")
        #expect(HoursFormat.week(today.monday.adding(days: -7), today: today) == "Last week")
        #expect(HoursFormat.week(today.monday.adding(days: -14), today: today) == "16 Nov to 22 Nov")
        #expect(HoursFormat.relativeDay(today.adding(days: -1), today: today) == "Yesterday")
        #expect(HoursFormat.relativeDay(today.adding(days: -2), today: today) == "Mon 30 Nov")
    }

    @Test func `the timer survives in UserDefaults and rounds to whole minutes`() throws {
        let defaults = try #require(UserDefaults(suiteName: "HoursDecodingTests"))
        defaults.removePersistentDomain(forName: "HoursDecodingTests")
        #expect(HoursTimerState.load(from: defaults) == HoursTimerState())
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let state = HoursTimerState(startedAt: start, areaId: "a", note: "Deep work", tags: "pozzy")
        state.save(to: defaults)
        let loaded = HoursTimerState.load(from: defaults)
        #expect(loaded == state)
        #expect(loaded.isRunning)
        #expect(loaded.minutes(at: start.addingTimeInterval(20)) == 1)
        #expect(loaded.minutes(at: start.addingTimeInterval(95 * 60 + 40)) == 96)
        defaults.removePersistentDomain(forName: "HoursDecodingTests")
    }

    @Test func `the log body sends a cleared area and note as null`() throws {
        let body = HoursLogBody(date: Day("2026-12-02"), minutes: 30, areaId: nil, tags: [], note: nil)
        let json = try #require(String(data: API.makeEncoder().encode(body), encoding: .utf8))
        #expect(json.contains(#""area_id":null"#))
        #expect(json.contains(#""note":null"#))
        #expect(json.contains(#""date":"2026-12-02""#))
        let timer = HoursLogBody(date: nil, minutes: 5, areaId: "x", tags: ["a"], note: "n")
        let timerJSON = try #require(String(data: API.makeEncoder().encode(timer), encoding: .utf8))
        #expect(!timerJSON.contains("date"))
    }
}
