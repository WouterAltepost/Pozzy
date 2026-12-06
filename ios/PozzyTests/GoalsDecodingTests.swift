import Foundation
import Testing
@testable import Pozzy

/// Fixtures are real answers of the local API: `GET /api/goals`, `GET /api/dos?from&to` (one do
/// rolled over three times) and `POST /api/dos/suggest` with AI off.
struct GoalsDecodingTests {
    static let week = #"""
    {"data": {"goals": [{"area_id": "13141103-aead-4b58-a8bc-1d66257c8775", "current_value": 1.0, "done": false, "id": "5836c541-dfe2-4f8a-9a9a-28e4c3327dcc", "notes": null, "progress": 0.3333333333333333, "target_value": 3.0, "title": "Run three times", "week_start": "2026-11-30"}, {"area_id": "214aa5d8-84bb-4e87-b7ae-fec50271a785", "current_value": 0.0, "done": false, "id": "53741a27-e35a-47fa-8e9e-f7e0b3b872d5", "notes": "Methods first", "progress": null, "target_value": null, "title": "Finish thesis chapter 2 draft", "week_start": "2026-11-30"}, {"area_id": "eed76317-194b-4f2a-99b6-c3f4129e761d", "current_value": 35.0, "done": false, "id": "6707dd31-420c-4672-80b8-bb35ad828bb6", "notes": null, "progress": 0.35, "target_value": 100.0, "title": "Read 100 pages", "week_start": "2026-11-30"}, {"area_id": "14b3f227-4f75-4af5-8e50-cd6293b115e0", "current_value": 0.0, "done": true, "id": "48e9113c-0e28-414c-ab29-f28f5e67ae6e", "notes": null, "progress": 1.0, "target_value": null, "title": "Ship client demo", "week_start": "2026-11-30"}], "week_start": "2026-11-30"}, "error": null}
    """#

    static let dos = #"""
    {"data": [{"date": "2026-12-02", "done": false, "id": "80962c5e-40a8-43d5-8095-349a0ff4ba66", "position": 1, "roll_count": 0, "rolled_from_date": null, "task_id": null, "title": "Call the bank", "warning": false}, {"date": "2026-12-02", "done": false, "id": "1127f9f4-2053-49ac-8591-f1eba207c64d", "position": 2, "roll_count": 0, "rolled_from_date": null, "task_id": "71b223f2-6dbc-408b-907f-033da17d8ead", "title": "Submit thesis chapter 2", "warning": false}, {"date": "2026-12-02", "done": true, "id": "b150792c-d494-425e-a5f7-a833039a6eb0", "position": 3, "roll_count": 0, "rolled_from_date": null, "task_id": null, "title": "Gym session", "warning": false}, {"date": "2026-12-02", "done": false, "id": "cd6eea9b-bde7-4c03-97d2-fbfe580e2a21", "position": 4, "roll_count": 0, "rolled_from_date": null, "task_id": null, "title": "Update CV", "warning": false}, {"date": "2026-12-02", "done": false, "id": "47acf396-bae4-43cf-8d71-b8bec31631ac", "position": 5, "roll_count": 3, "rolled_from_date": "2026-11-29", "task_id": null, "title": "Email landlord about heating", "warning": true}, {"date": "2026-12-03", "done": false, "id": "98ba4aaa-b33a-4d0b-8c08-7f8d05f209b2", "position": 1, "roll_count": 0, "rolled_from_date": null, "task_id": null, "title": "Prepare demo slides", "warning": false}], "error": null}
    """#

    static let suggestions = #"""
    {"data": {"date": "2026-12-03", "source": "deterministic", "suggestions": [{"reason": "Unfinished yesterday", "task_id": null, "title": "Call the bank"}, {"reason": "Unfinished yesterday", "task_id": "71b223f2-6dbc-408b-907f-033da17d8ead", "title": "Submit thesis chapter 2"}, {"reason": "Unfinished yesterday", "task_id": null, "title": "Update CV"}]}, "error": null}
    """#

    @Test func `decodes the weekly goals`() throws {
        let week: GoalsWeek = try API.unwrap(Data(Self.week.utf8), status: 200, decoder: API.makeDecoder())
        #expect(week.weekStart == Day("2026-11-30"))
        #expect(week.goals.count == 4)
        let run = week.goals[0]
        #expect(run.hasTarget)
        #expect(run.targetValue == 3)
        #expect(run.currentValue == 1)
        #expect(abs((run.progress ?? 0) - 1.0 / 3.0) < 0.0001)
        let thesis = week.goals[1]
        #expect(!thesis.hasTarget)
        #expect(thesis.progress == nil)
        #expect(thesis.notes == "Methods first")
        #expect(week.goals[3].done)
    }

    @Test func `decodes do's with their rollover`() throws {
        let items: [GoalsDailyDo] = try API.unwrap(Data(Self.dos.utf8), status: 200, decoder: API.makeDecoder())
        #expect(items.count == 6)
        #expect(items[1].taskId == "71b223f2-6dbc-408b-907f-033da17d8ead")
        #expect(items[2].done)
        let landlord = items[4]
        #expect(landlord.rollCount == 3)
        #expect(landlord.warning)
        #expect(landlord.rolledFromDate == Day("2026-11-29"))
        #expect(GoalsFormat.rolled(landlord) == "Rolled 3x")
        #expect(GoalsFormat.rolled(items[0]) == nil)
        #expect(items[5].date == Day("2026-12-03"))
    }

    @Test func `decodes suggestions`() throws {
        let result: GoalsDoSuggestions = try API.unwrap(Data(Self.suggestions.utf8), status: 200, decoder: API.makeDecoder())
        #expect(result.date == Day("2026-12-03"))
        #expect(!result.byClaude)
        #expect(result.suggestions.map(\.title) == ["Call the bank", "Submit thesis chapter 2", "Update CV"])
        #expect(result.suggestions[1].taskId != nil)
        #expect(Set(result.suggestions.map(\.id)).count == 3)
    }

    @Test func `a goal edit leaves done out unless it changed`() throws {
        let plain = try encode(GoalsGoalBody(title: "Run", areaId: nil, targetValue: 3, notes: nil))
        #expect(plain["title"] as? String == "Run")
        #expect(plain["target_value"] as? Double == 3)
        #expect(plain["area_id"] is NSNull)
        #expect(plain["notes"] is NSNull)
        #expect(!plain.keys.contains("done"))
        #expect(!plain.keys.contains("current_value"))
        #expect(!plain.keys.contains("week_start"))

        var changed = GoalsGoalBody(title: "Run", areaId: "a", targetValue: nil, notes: "x")
        changed.done = true
        changed.currentValue = 2
        changed.weekStart = Day("2026-11-30")
        let json = try encode(changed)
        #expect(json["done"] as? Bool == true)
        #expect(json["current_value"] as? Double == 2)
        #expect(json["week_start"] as? String == "2026-11-30")
        #expect(json["target_value"] is NSNull)
    }

    @Test func `the do body only sends what it has`() throws {
        let json = try encode(GoalsDoCreateBody(date: "2026-12-02", title: "Call the bank"))
        #expect(json.keys.sorted() == ["date", "title"])
        let full = try encode(GoalsDoCreateBody(date: "2026-12-02", title: "x", taskId: "t", done: true, position: 4))
        #expect(full["task_id"] as? String == "t")
        #expect(full["position"] as? Int == 4)
    }

    @Test func `week labels`() throws {
        let monday = try #require(Day("2026-11-30"))
        #expect(GoalsFormat.weekTitle(monday, current: monday) == "This week")
        #expect(GoalsFormat.weekTitle(monday.adding(days: -7), current: monday) == "Last week")
        #expect(GoalsFormat.weekTitle(monday.adding(days: 7), current: monday) == "Next week")
        #expect(GoalsFormat.weekTitle(monday.adding(days: -21), current: monday) == "Week 46")
        #expect(GoalsFormat.weekRange(monday) == "30 Nov to 6 Dec")
        #expect(GoalsFormat.weekRange(monday.adding(days: 7)) == "7 to 13 Dec")
        #expect(GoalsFormat.shortDay(try #require(Day("2026-12-02"))) == "Wed 2 Dec")
        #expect(GoalsFormat.parseNumber("2,5") == 2.5)
        #expect(GoalsFormat.number(35) == "35")
    }

    private func encode(_ value: some Encodable) throws -> [String: Any] {
        let data = try API.makeEncoder().encode(value)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
}
