import Foundation
import Testing
@testable import Pozzy

/// Fixtures are real answers from the local stack (`api/scripts/local_ios_stack.py`) with AI off,
/// so the draft is the rules fallback.
struct ReviewDecodingTests {
    static let draft = #"""
    {"data":{"created_at":"2026-12-02T22:12:19+01:00","finalized":false,"finalized_at":null,"generated_at":"2026-12-02T22:12:19.816501+01:00","id":"042ae6c9-4ffe-4102-adc5-b7402c16d62b","next_week_focus":[{"area":"Work","reason":"Missed this week, carried over","target_value":null,"task_id":null,"title":"Ship the invoice export"},{"area":"Health","reason":"Missed this week, carried over","target_value":null,"task_id":null,"title":"Run three times"},{"area":"Study","reason":"Deadline 2026-12-03","target_value":null,"task_id":"e674ee34-f491-453d-a432-1f2cfb49cc5f","title":"Problem set 4"},{"area":"Study","reason":"Deadline 2026-12-08","target_value":null,"task_id":"67340db9-74da-497e-bac5-08841cb4be36","title":"Group presentation"},{"area":"Study","reason":"Deadline 2026-12-11","target_value":null,"task_id":"cab9f615-a7c3-45e4-b49e-04185b9d3244","title":"Midterm exam"}],"notes":null,"reflection":"Week of 2026-11-23: 1 of 3 weekly goals done, 0 tasks completed, 7.0 hours logged.\n\nThree do's: 2 of 3 done (67%), 0 rolled over.\n\nHours under target: Work 4.0/16.0h.","reflection_source":"deterministic","stats":{"deadlines":{"done":[],"upcoming":[{"course":"Corporate Finance","due":"2026-12-03","task_id":"e674ee34-f491-453d-a432-1f2cfb49cc5f","title":"Problem set 4"},{"course":"Behavioural Economics","due":"2026-12-08","task_id":"67340db9-74da-497e-bac5-08841cb4be36","title":"Group presentation"},{"course":"Corporate Finance","due":"2026-12-11","task_id":"cab9f615-a7c3-45e4-b49e-04185b9d3244","title":"Midterm exam"}]},"dos":{"done":2,"missed":["Read chapter 5"],"rate":0.667,"rolled":0,"total":3},"emails":{"handled":0,"open_urgent":0,"received":0},"goals":{"done":1,"items":[{"area":"Work","done":false,"progress":null,"title":"Ship the invoice export"},{"area":"Health","done":false,"progress":"2/3","title":"Run three times"},{"area":"Study","done":true,"progress":null,"title":"Finish problem set 3"}],"total":3},"hours":{"areas":[{"area":"Study","hours":3.0,"target_hours":null},{"area":"Work","hours":4.0,"target_hours":16.0}],"total_hours":7.0},"open_task_candidates":[{"area":"Study","due_date":"2026-12-03","id":"e674ee34-f491-453d-a432-1f2cfb49cc5f","quadrant":"do","title":"Problem set 4 (FIN301)"},{"area":"Study","due_date":"2026-12-08","id":"67340db9-74da-497e-bac5-08841cb4be36","quadrant":"schedule","title":"Group presentation (ECO240)"},{"area":"Study","due_date":"2026-12-11","id":"cab9f615-a7c3-45e4-b49e-04185b9d3244","quadrant":"schedule","title":"Midterm exam (FIN301)"},{"area":"Study","due_date":"2027-01-15","id":"ed8ad691-0e36-4dd6-acb1-ecb54624ab0a","quadrant":"schedule","title":"Proposal draft (Thesis seminar)"}],"tasks":{"created":0,"done":0,"done_by_area":{},"done_titles":[],"open":4,"overdue":0},"trackers":[{"area":"Health","completion":0.8,"name":"Gym","streak":1,"target":1.0,"type":"daily_bool","week_total":4.0},{"area":"Personal","completion":0.857,"name":"Read 20 pages","streak":1,"target":1.0,"type":"daily_bool","week_total":6.0},{"area":"Health","completion":0.857,"name":"Meditate","streak":1,"target":1.0,"type":"daily_bool","week_total":6.0},{"area":"Health","completion":0.857,"name":"Water","streak":0,"target":2.0,"type":"numeric","week_total":13.0},{"area":"Work","completion":0.667,"name":"Deep work","streak":0,"target":90.0,"type":"duration","week_total":441.0},{"area":"Health","completion":1.0,"name":"Run","streak":1,"target":3.0,"type":"weekly_count","week_total":4.0},{"area":"Health","completion":1.0,"name":"Sauna","streak":16,"target":1.0,"type":"daily_bool","week_total":6.0},{"area":"Study","completion":0.5,"name":"Duolingo","streak":0,"target":1.0,"type":"daily_bool","week_total":3.0}],"week_end":"2026-11-29","week_start":"2026-11-23"},"updated_at":"2026-12-02T22:12:19+01:00","week_start":"2026-11-23"},"error":null}
    """#

    /// `POST /api/reviews/<week>/finalize`, with the stats left out.
    static let finalized = #"""
    {"data":{"created_goals":[{"area_id":"d66c6f66-2238-4041-85f0-06bc2e408986","current_value":0.0,"done":false,"id":"718e53db-5412-450d-9deb-8ff8a4fd40ee","notes":null,"progress":0.0,"target_value":2.0,"title":"Gym twice","week_start":"2026-11-23"}],"review":{"created_at":"2026-12-02T22:12:29+01:00","finalized":true,"finalized_at":"2026-12-02T22:12:29.615396+01:00","generated_at":"2026-12-02T22:12:29.583672+01:00","id":"2a9e1666-35bc-46a5-9b77-a6843acbef0f","next_week_focus":[{"area":"Health","reason":"","target_value":2.0,"task_id":null,"title":"Gym twice"}],"notes":"Slow week.","reflection":"Week of 2026-11-16: 0 of 0 weekly goals done, 0 tasks completed, 0.0 hours logged.\n\nHabits under half: Deep work, Run.\n\nHours under target: Work 0.0/16.0h.","reflection_source":"deterministic","stats":null,"updated_at":"2026-12-02T22:12:29+01:00","week_start":"2026-11-16"}},"error":null}
    """#

    static let list = #"""
    {"data":[{"created_at":"2026-12-02T22:12:19+01:00","finalized":false,"finalized_at":null,"generated_at":"2026-12-02T22:12:19.816501+01:00","id":"042ae6c9-4ffe-4102-adc5-b7402c16d62b","next_week_focus":[{"area":"Work","reason":"Missed this week, carried over","target_value":null,"task_id":null,"title":"Ship the invoice export"},{"area":"Health","reason":"Missed this week, carried over","target_value":null,"task_id":null,"title":"Run three times"},{"area":"Study","reason":"Deadline 2026-12-03","target_value":null,"task_id":"e674ee34-f491-453d-a432-1f2cfb49cc5f","title":"Problem set 4"},{"area":"Study","reason":"Deadline 2026-12-08","target_value":null,"task_id":"67340db9-74da-497e-bac5-08841cb4be36","title":"Group presentation"},{"area":"Study","reason":"Deadline 2026-12-11","target_value":null,"task_id":"cab9f615-a7c3-45e4-b49e-04185b9d3244","title":"Midterm exam"}],"notes":null,"reflection":"Week of 2026-11-23: 1 of 3 weekly goals done, 0 tasks completed, 7.0 hours logged.\n\nThree do's: 2 of 3 done (67%), 0 rolled over.\n\nHours under target: Work 4.0/16.0h.","reflection_source":"deterministic","stats":null,"updated_at":"2026-12-02T22:12:19+01:00","week_start":"2026-11-23"},{"created_at":"2026-12-02T22:12:29+01:00","finalized":true,"finalized_at":"2026-12-02T22:12:29.615396+01:00","generated_at":"2026-12-02T22:12:29.583672+01:00","id":"2a9e1666-35bc-46a5-9b77-a6843acbef0f","next_week_focus":[{"area":"Health","reason":"","target_value":2.0,"task_id":null,"title":"Gym twice"}],"notes":"Slow week.","reflection":"Week of 2026-11-16: 0 of 0 weekly goals done, 0 tasks completed, 0.0 hours logged.\n\nHabits under half: Deep work, Run.\n\nHours under target: Work 0.0/16.0h.","reflection_source":"deterministic","stats":null,"updated_at":"2026-12-02T22:12:29+01:00","week_start":"2026-11-16"}],"error":null}
    """#

    private func decode<T: Decodable>(_ json: String) throws -> T {
        try API.unwrap(Data(json.utf8), status: 200, decoder: API.makeDecoder())
    }

    @Test func `decodes a draft with its stats snapshot`() throws {
        let review: ReviewRecord = try decode(Self.draft)
        #expect(review.weekStart == Day("2026-11-23"))
        #expect(!review.finalized)
        #expect(review.finalizedAt == nil)
        #expect(review.generatedAt != nil)
        #expect(review.reflectionSource == .deterministic)
        #expect(review.paragraphs.count == 3)
        #expect(review.notes == nil)
        #expect(review.nextWeekFocus.count == 5)
        #expect(review.nextWeekFocus[0].area == "Work")
        #expect(review.nextWeekFocus[2].taskId == "e674ee34-f491-453d-a432-1f2cfb49cc5f")

        let stats = try #require(review.stats)
        #expect(stats.weekEnd == Day("2026-11-29"))
        #expect(stats.goals.done == 1 && stats.goals.total == 3)
        #expect(stats.goals.items[1].progress == "2/3")
        #expect(stats.dos.rate == 0.667)
        #expect(stats.dos.missed == ["Read chapter 5"])
        #expect(stats.trackers.count == 8)
        #expect(stats.trackers[6].streak == 16)
        #expect(stats.hours.totalHours == 7)
        #expect(stats.hours.areas[1].targetHours == 16)
        #expect(stats.tasks.open == 4)
        #expect(stats.deadlines.upcoming[0].due == Day("2026-12-03"))
        #expect(stats.emails?.received == 0)
    }

    @Test func `decodes the finalize answer and its created goals`() throws {
        let result: ReviewFinalizeResult = try decode(Self.finalized)
        #expect(result.review.finalized)
        #expect(result.review.finalizedAt != nil)
        #expect(result.review.notes == "Slow week.")
        #expect(result.review.stats == nil)
        #expect(result.review.nextWeekFocus[0].targetValue == 2)
        #expect(result.createdGoals.count == 1)
        #expect(result.createdGoals[0].title == "Gym twice")
        #expect(result.createdGoals[0].weekStart == Day("2026-11-23"))
    }

    @Test func `decodes the list of past reviews`() throws {
        let list: [ReviewSummary] = try decode(Self.list)
        #expect(list.map(\.weekStart) == [Day("2026-11-23"), Day("2026-11-16")])
        #expect(list.map(\.finalized) == [false, true])
    }

    @Test func `an unreadable stats snapshot does not stop the review from opening`() throws {
        let json = #"{"data": {"id": "r1", "week_start": "2026-11-30", "stats": {"goals": "old shape"}, "reflection": null, "reflection_source": "claude", "notes": "n", "next_week_focus": null, "finalized": false, "finalized_at": null, "generated_at": null}, "error": null}"#
        let review: ReviewRecord = try decode(json)
        #expect(review.stats == nil)
        #expect(review.reflectionSource == .claude)
        #expect(review.nextWeekFocus.isEmpty)
        #expect(review.paragraphs.isEmpty)
    }

    @Test func `no review yet is null data`() throws {
        let review: ReviewRecord? = try API.unwrapOptional(Data(#"{"data":null,"error":null}"#.utf8), status: 200, decoder: API.makeDecoder())
        #expect(review == nil)
    }

    @Test func `the focus list encodes in snake case`() throws {
        let body = ReviewFocusBody(nextWeekFocus: [ReviewFocusItem(title: "Gym twice", area: "Health", targetValue: 2, taskId: nil, reason: "")])
        let json = try JSONSerialization.jsonObject(with: API.makeEncoder().encode(body)) as? [String: Any]
        let items = try #require(json?["next_week_focus"] as? [[String: Any]])
        #expect(items[0]["title"] as? String == "Gym twice")
        #expect(items[0]["target_value"] as? Double == 2)
    }

    @Test func `week and number labels`() throws {
        let thisWeek = try #require(Day("2026-11-30"))
        #expect(ReviewFormat.weekTitle(thisWeek, thisWeek: thisWeek) == "This week")
        #expect(ReviewFormat.weekTitle(try #require(Day("2026-11-23")), thisWeek: thisWeek) == "Last week")
        #expect(ReviewFormat.weekTitle(try #require(Day("2026-11-16")), thisWeek: thisWeek) == "Week 47")
        #expect(ReviewFormat.weekRange(thisWeek) == "Week 49 · 30 Nov to 6 Dec")
        #expect(ReviewFormat.percent(0.667) == "67%")
        #expect(ReviewFormat.percent(nil) == "-")
        #expect(ReviewFormat.hours(ReviewStats.Hours.Area(area: "Work", hours: 4, targetHours: 16)) == "4h of 16h")
        #expect(ReviewFormat.hours(ReviewStats.Hours.Area(area: "Study", hours: 3.5, targetHours: nil)) == "3.5h")
    }
}
