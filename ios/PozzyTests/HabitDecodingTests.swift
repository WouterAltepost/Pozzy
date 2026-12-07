import Foundation
import Testing
@testable import Pozzy

struct HabitDecodingTests {
    static let week = """
    {"data": {"week_start": "2026-11-30", "week_end": "2026-12-06", "today": "2026-12-01", "trackers": [
      {"id": "a1", "name": "Gym", "area_id": null, "type": "daily_bool", "target_value": null, "target_period": "day",
       "unit": null, "active": true, "sort_order": 0, "schedule": "every_n_days", "schedule_days": null, "schedule_n": 2,
       "icon": "barbell", "ask_in_review": true, "reminder_time": "07:30", "created_at": "2026-10-01T10:00:00+00:00", "area_name": "Health",
       "area_color": "#2E9E6A", "week_total": 1.0, "week_met": null, "completion": 1.0, "streak": 4, "best_streak": 9,
       "next_due": "2026-12-02",
       "days": [
         {"date": "2026-11-30", "value": 1.0, "note": "legs", "status": "done", "met": true, "due": true},
         {"date": "2026-12-01", "value": null, "note": null, "status": null, "met": false, "due": false},
         {"date": "2026-12-02", "value": null, "note": null, "status": null, "met": false, "due": true},
         {"date": "2026-12-03", "value": 0, "note": null, "status": "skipped", "met": false, "due": true},
         {"date": "2026-12-04", "value": null, "note": null, "status": null, "met": false, "due": true},
         {"date": "2026-12-05", "value": null, "note": null, "status": null, "met": false, "due": true},
         {"date": "2026-12-06", "value": null, "note": null, "status": null, "met": false, "due": true}
       ]},
      {"id": "b2", "name": "Run", "area_id": "x", "type": "weekly_count", "target_value": 3, "target_period": "week",
       "unit": null, "active": true, "sort_order": 1, "schedule": "daily", "schedule_days": null, "schedule_n": null,
       "icon": "run", "ask_in_review": false, "reminder_time": null, "created_at": null, "area_name": null, "area_color": null,
       "week_total": 1, "week_met": false, "completion": 0.333, "streak": 0, "best_streak": 2, "next_due": null,
       "days": []}
    ]}, "error": null}
    """

    @Test func `decodes the week grid from snake case`() throws {
        let grid: WeekGrid = try API.unwrap(Data(Self.week.utf8), status: 200, decoder: API.makeDecoder())
        #expect(grid.today == Day("2026-12-01"))
        #expect(grid.trackers.count == 2)
        let gym = grid.trackers[0]
        #expect(gym.schedule == .everyNDays)
        #expect(gym.scheduleN == 2)
        #expect(gym.bestStreak == 9)
        #expect(gym.nextDue == Day("2026-12-02"))
        #expect(gym.areaColor == "#2E9E6A")
        #expect(gym.days[3].status == .skipped)
        #expect(gym.symbol == "dumbbell")
        #expect(grid.trackers[1].isWeekly)
        #expect(gym.askInReview && !grid.trackers[1].askInReview)
    }

    @Test func `the error envelope becomes a server error`() {
        let body = #"{"data": null, "error": {"code": "not_found", "message": "Tracker not found"}}"#
        #expect(throws: APIError.server(code: "not_found", message: "Tracker not found", status: 404)) {
            let _: WeekGrid = try API.unwrap(Data(body.utf8), status: 404, decoder: API.makeDecoder())
        }
    }

    @Test func `a non JSON error page becomes an HTTP error`() {
        #expect(throws: APIError.http(502)) {
            let _: WeekGrid = try API.unwrap(Data("<html>Bad gateway</html>".utf8), status: 502, decoder: API.makeDecoder())
        }
    }

    @Test func `today splits due, not due and weekly habits`() throws {
        let grid: WeekGrid = try API.unwrap(Data(Self.week.utf8), status: 200, decoder: API.makeDecoder())
        let today = try #require(Day("2026-12-01"))
        let summary = TodaySummary(habits: grid.trackers, day: today)
        #expect(summary.due.isEmpty)
        #expect(summary.notDue.map(\.id) == ["a1"])
        #expect(summary.weekly.map(\.id) == ["b2"])
        #expect(grid.trackers[0].state(on: today, today: today) == .off)
        #expect(grid.trackers[0].meta(on: today, today: today) == "Next tomorrow")

        let monday = try #require(Day("2026-11-30"))
        let mondaySummary = TodaySummary(habits: grid.trackers, day: monday)
        #expect(mondaySummary.counted == 1)
        #expect(mondaySummary.allDone)
    }
}
