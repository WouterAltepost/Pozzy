import Foundation
import Testing
@testable import Pozzy

struct HabitConsistencyTests {
    private func series(_ json: String) throws -> HabitSeries {
        try API.unwrap(Data(json.utf8), status: 200, decoder: API.makeDecoder())
    }

    static let json = """
    {"data": {"from": "2026-11-16", "to": "2026-12-02", "weeks": 3, "series": [
      {"tracker": {"id": "a", "name": "Gym", "area_id": null, "type": "daily_bool", "target_value": null, "target_period": "day", "unit": null,
                   "active": true, "sort_order": 0, "schedule": "weekdays", "schedule_days": 21, "schedule_n": null, "icon": "barbell", "reminder_time": null, "created_at": "2026-11-20T10:00:00"},
       "points": [], "weekly": [
         {"week_start": "2026-11-16", "sum": 0, "avg": null, "count": 0, "met_days": 0, "due_days": 0, "started": false},
         {"week_start": "2026-11-23", "sum": 2, "avg": 1, "count": 2, "met_days": 2, "due_days": 4, "started": true},
         {"week_start": "2026-11-30", "sum": 1, "avg": 1, "count": 1, "met_days": 1, "due_days": 1, "started": true}]},
      {"tracker": {"id": "b", "name": "Run", "area_id": null, "type": "weekly_count", "target_value": 3, "target_period": "week", "unit": null,
                   "active": true, "sort_order": 1, "schedule": "daily", "schedule_days": null, "schedule_n": null, "icon": "run", "reminder_time": null, "created_at": "2026-11-20T10:00:00"},
       "points": [], "weekly": [
         {"week_start": "2026-11-16", "sum": 0, "avg": null, "count": 0, "met_days": null, "due_days": null, "started": false},
         {"week_start": "2026-11-23", "sum": 6, "avg": 1, "count": 6, "met_days": null, "due_days": null, "started": true},
         {"week_start": "2026-11-30", "sum": 0, "avg": null, "count": 0, "met_days": null, "due_days": null, "started": true}]}
    ]}, "error": null}
    """

    @Test func `weeks before any habit started are trimmed`() throws {
        let data = HabitConsistency(series: try series(Self.json))
        #expect(data.weeks == [Day("2026-11-23")!, Day("2026-11-30")!])
    }

    @Test func `yes or no habits use met over due days`() throws {
        let gym = try #require(HabitConsistency(series: try series(Self.json)).rows.first { $0.id == "a" })
        #expect(gym.pct == [50, 100])
        #expect(gym.text.first == "2 of 4 due days")
    }

    @Test func `counts use the week target and the empty running week is blank`() throws {
        let run = try #require(HabitConsistency(series: try series(Self.json)).rows.first { $0.id == "b" })
        #expect(run.pct[0] == 200)
        #expect(run.pct[1] == nil)
    }

    @Test func `overall caps each habit at 100 percent`() throws {
        let data = HabitConsistency(series: try series(Self.json))
        #expect(data.overall[0] == 75)   // (50 + min(100, 200)) / 2
        #expect(data.overall[1] == 100)  // only Gym has a value this week
    }

    @Test func `the editor body sends null to clear area, goal and reminder`() throws {
        let body = HabitBody(name: "Read", icon: "book", type: .dailyBool, areaId: nil, targetValue: nil, targetPeriod: .day,
                             unit: nil, reminderTime: nil, schedule: .weekdays, scheduleDays: 31, scheduleN: nil, active: true)
        let json = try #require(String(data: API.makeEncoder().encode(body), encoding: .utf8))
        #expect(json.contains(#""area_id":null"#))
        #expect(json.contains(#""reminder_time":null"#))
        #expect(json.contains(#""schedule_days":31"#))
        #expect(!json.contains("schedule_n"))
    }
}
