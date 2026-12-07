import Foundation
import Testing
@testable import Pozzy

/// Fixtures are real answers from the local stack (`api/scripts/local_ios_stack.py`, run on
/// Monday 7 Dec 2026): week 48 submitted and reported, week 49 a draft that plans week 50,
/// week 50 the row the Sunday job makes. The check-in keeps Gym and Run (a week habit); the
/// reasons are Gym's.
struct ReviewDecodingTests {
    static let active = #"""
    {"data":{"checkin":{"closes_at":"2026-12-09T20:00:00+01:00","habit_count":3,"opens_at":"2026-12-06T20:00:00+01:00","range_label":"30 Nov to 6 Dec 2026","started":true,"status":"open","submitted_at":null,"week_number":49,"week_start":"2026-11-30"},"intention":{"text":"Gym before class on Tuesday","week_start":"2026-12-07"}},"error":null}
    """#

    static let archive = #"""
    {"data":[{"completion":null,"finalized":false,"has_reflection":false,"has_report":false,"id":"79331554-e22e-4134-9f0b-144aff0af90b","intent_next":null,"range_label":"7 to 13 Dec 2026","rating":null,"report_headline":null,"report_sent_at":null,"report_source":null,"status":"upcoming","submitted_at":null,"tags":[],"week_note":null,"week_number":50,"week_start":"2026-12-07"},{"completion":null,"finalized":false,"has_reflection":false,"has_report":false,"id":"2e990797-e74b-4aa9-9a7b-fe47d604e912","intent_next":"Gym before class on Tuesday","range_label":"30 Nov to 6 Dec 2026","rating":3,"report_headline":null,"report_sent_at":null,"report_source":null,"status":"open","submitted_at":null,"tags":["exams"],"week_note":null,"week_number":49,"week_start":"2026-11-30"},{"completion":0.796,"finalized":false,"has_reflection":false,"has_report":true,"id":"89c614a2-6d0f-4c8a-81a5-000a10390eb7","intent_next":"Gym before class on Tuesday","range_label":"23 to 29 Nov 2026","rating":4,"report_headline":"80% of your habits done, level with last week","report_sent_at":"2026-12-07T11:53:36.942949+01:00","report_source":"deterministic","status":"sent","submitted_at":"2026-12-07T11:53:36.929249+01:00","tags":["deadlines","social week"],"week_note":"Good rhythm until Friday.","week_number":48,"week_start":"2026-11-23"}],"error":null}
    """#

    static let checkin = #"""
    {"data":{"checkin":{"energy":null,"intent_kept":"partly","intent_next":"Gym before class on Tuesday","mood":null,"other_note":null,"rating":3,"sleep":null,"stress":null,"submitted_at":null,"tags":["exams"],"week_note":null,"weekend_note":null},"closes_at":"2026-12-09T20:00:00+01:00","habit_count":3,"habits":[{"answer":{"blockers":["busy_study"],"flags":[{"code":"missed_days","kind":"slipped","text":"Missed 1 of 5 due days (Wed)"},{"code":"below_average","kind":"slipped","text":"80% this week against 100% over the last 2 weeks"},{"code":"streak_ended","kind":"slipped","text":"Streak of 15 days ended on Wed"},{"code":"streak_record","kind":"went_well","text":"New best streak: 15 days"}],"helpers":[],"note":"Exam week","tracker_id":"7b1a083e-f868-4b68-85ce-cfe3451e17ed","week_start":"2026-11-30"},"avg_4w":1.0,"best_streak":15,"days":[{"date":"2026-11-30","note":null,"state":"done","value":1.0,"weekday":"Mon"},{"date":"2026-12-01","note":null,"state":"done","value":1.0,"weekday":"Tue"},{"date":"2026-12-02","note":null,"state":"missed","value":null,"weekday":"Wed"},{"date":"2026-12-03","note":null,"state":"done","value":1.0,"weekday":"Thu"},{"date":"2026-12-04","note":"travel","state":"skipped","value":null,"weekday":"Fri"},{"date":"2026-12-05","note":null,"state":"off","value":null,"weekday":"Sat"},{"date":"2026-12-06","note":null,"state":"done","value":1.0,"weekday":"Sun"}],"done":4,"due":5,"flags":[{"code":"missed_days","kind":"slipped","text":"Missed 1 of 5 due days (Wed)"},{"code":"below_average","kind":"slipped","text":"80% this week against 100% over the last 2 weeks"},{"code":"streak_ended","kind":"slipped","text":"Streak of 15 days ended on Wed"},{"code":"streak_record","kind":"went_well","text":"New best streak: 15 days"}],"notes":[{"date":"2026-12-04","note":"travel","state":"skipped","weekday":"Fri"}],"rate":0.8,"streak":2,"summary":"Done Mon, Tue, Thu and Sun, missed Wed, skipped Fri","tracker":{"active":true,"area_id":"088dc8ad-a245-4b5c-8d56-ab03ef03a44d","ask_in_review":true,"created_at":"2026-12-07T10:53:36","icon":"barbell","id":"7b1a083e-f868-4b68-85ce-cfe3451e17ed","name":"Gym","reminder_time":null,"schedule":"weekdays","schedule_days":21,"schedule_n":null,"sort_order":0,"target_period":"day","target_value":1.0,"type":"daily_bool","unit":null}},{"answer":null,"avg_4w":0.667,"best_streak":2,"days":[{"date":"2026-11-30","note":null,"state":"off","value":null,"weekday":"Mon"},{"date":"2026-12-01","note":null,"state":"off","value":null,"weekday":"Tue"},{"date":"2026-12-02","note":null,"state":"done","value":1.0,"weekday":"Wed"},{"date":"2026-12-03","note":null,"state":"done","value":1.0,"weekday":"Thu"},{"date":"2026-12-04","note":null,"state":"off","value":null,"weekday":"Fri"},{"date":"2026-12-05","note":null,"state":"done","value":1.0,"weekday":"Sat"},{"date":"2026-12-06","note":null,"state":"off","value":null,"weekday":"Sun"}],"done":3.0,"due":3.0,"flags":[{"code":"perfect_week","kind":"went_well","text":"Week target met: 3 of 3"},{"code":"above_average","kind":"went_well","text":"100% this week against 67% over the last 2 weeks"}],"notes":[],"rate":1.0,"streak":2,"summary":"3 of 3 this week (Wed, Thu and Sat)","tracker":{"active":true,"area_id":"088dc8ad-a245-4b5c-8d56-ab03ef03a44d","ask_in_review":true,"created_at":"2026-12-07T10:53:36","icon":"run","id":"aba4e53f-e712-47ae-ace4-15375875c516","name":"Run","reminder_time":null,"schedule":"daily","schedule_days":null,"schedule_n":null,"sort_order":5,"target_period":"week","target_value":3.0,"type":"weekly_count","unit":null}}],"last_intent":"Gym before class on Tuesday","opens_at":"2026-12-06T20:00:00+01:00","overview":{"asked":3,"completion":0.775,"habits":8},"range_label":"30 Nov to 6 Dec 2026","reasons":{"blockers":[{"code":"busy_study","label":"Busy with study"},{"code":"busy_work","label":"Busy with work"},{"code":"low_energy","label":"Low energy"}],"helpers":[{"code":"fixed_slot","label":"Fixed time slot"},{"code":"planned_ahead","label":"Planned ahead"},{"code":"good_energy","label":"Good energy"}]},"started":true,"status":"open","submitted_at":null,"tag_suggestions":["exams","deadlines","busy at work","travel","holiday","sick","social week","family","going out","quiet week"],"week_end":"2026-12-06","week_number":49,"week_start":"2026-11-30"},"error":null}
    """#

    static let reasons = #"""
    {"data":{"answers":[{"blockers":[{"code":"busy_study","label":"Busy with study"}],"checked_in":false,"current":false,"done":4,"due":5,"flags":[{"code":"missed_days","kind":"slipped","text":"Missed 1 of 5 due days (Wed)"},{"code":"below_average","kind":"slipped","text":"80% this week against 100% over the last 2 weeks"},{"code":"streak_ended","kind":"slipped","text":"Streak of 15 days ended on Wed"},{"code":"streak_record","kind":"went_well","text":"New best streak: 15 days"}],"has_report":false,"helpers":[],"note":"Exam week","range_label":"30 Nov to 6 Dec 2026","rate":0.8,"rating":3,"tags":["exams"],"week_number":49,"week_start":"2026-11-30"},{"blockers":[{"code":"social","label":"Social plans"},{"code":"slept_badly","label":"Slept badly"}],"checked_in":true,"current":false,"done":6,"due":6,"flags":[{"code":"perfect_week","kind":"went_well","text":"Every due day done (6 of 6)"},{"code":"streak_record","kind":"went_well","text":"New best streak: 13 days"}],"has_report":true,"helpers":[],"note":"Skipped Saturday after the party","range_label":"23 to 29 Nov 2026","rate":1.0,"rating":4,"tags":["deadlines","social week"],"week_number":48,"week_start":"2026-11-23"}],"asked":true,"counts":{"all":{"blockers":[{"code":"busy_study","count":1,"label":"Busy with study"},{"code":"slept_badly","count":1,"label":"Slept badly"},{"code":"social","count":1,"label":"Social plans"}],"helpers":[],"since":"2026-11-23","weeks_answered":2},"recent":{"blockers":[{"code":"busy_study","count":1,"label":"Busy with study"},{"code":"slept_badly","count":1,"label":"Slept badly"},{"code":"social","count":1,"label":"Social plans"}],"helpers":[],"since":"2026-09-07","weeks_answered":2}},"tracker_id":"7b1a083e-f868-4b68-85ce-cfe3451e17ed","weeks":[{"blockers":[{"code":"social","label":"Social plans"},{"code":"slept_badly","label":"Slept badly"}],"checked_in":true,"current":false,"done":6,"due":6,"flags":[{"code":"perfect_week","kind":"went_well","text":"Every due day done (6 of 6)"},{"code":"streak_record","kind":"went_well","text":"New best streak: 13 days"}],"has_report":true,"helpers":[],"note":"Skipped Saturday after the party","range_label":"23 to 29 Nov 2026","rate":1.0,"rating":4,"tags":["deadlines","social week"],"week_number":48,"week_start":"2026-11-23"},{"blockers":[{"code":"busy_study","label":"Busy with study"}],"checked_in":false,"current":false,"done":4,"due":5,"flags":[{"code":"missed_days","kind":"slipped","text":"Missed 1 of 5 due days (Wed)"},{"code":"below_average","kind":"slipped","text":"80% this week against 100% over the last 2 weeks"},{"code":"streak_ended","kind":"slipped","text":"Streak of 15 days ended on Wed"},{"code":"streak_record","kind":"went_well","text":"New best streak: 15 days"}],"has_report":false,"helpers":[],"note":"Exam week","range_label":"30 Nov to 6 Dec 2026","rate":0.8,"rating":3,"tags":["exams"],"week_number":49,"week_start":"2026-11-30"},{"blockers":[],"checked_in":false,"current":true,"done":0,"due":1,"flags":[],"has_report":false,"helpers":[],"note":null,"range_label":"7 to 13 Dec 2026","rate":null,"rating":null,"tags":[],"week_number":50,"week_start":"2026-12-07"}]},"error":null}
    """#

    private func decode<T: Decodable>(_ json: String) throws -> T {
        try API.unwrap(Data(json.utf8), status: 200, decoder: API.makeDecoder())
    }

    @Test func `decodes the Today card and the intention`() throws {
        let info: ReviewTodayInfo = try decode(Self.active)
        let card = try #require(info.checkin)
        #expect(card.weekStart == Day("2026-11-30"))
        #expect(card.weekNumber == 49)
        #expect(card.status == .open)
        #expect(card.started)
        #expect(card.habitCount == 3)
        #expect(card.submittedAt == nil)
        #expect(card.closesAt > card.opensAt)
        #expect(info.intention?.text == "Gym before class on Tuesday")
        #expect(info.intention?.weekStart == Day("2026-12-07"))
    }

    @Test func `a quiet day has neither card nor intention`() throws {
        let info: ReviewTodayInfo = try decode(#"{"data":{"checkin":null,"intention":null},"error":null}"#)
        #expect(info.checkin == nil && info.intention == nil)
    }

    @Test func `decodes the archive rows`() throws {
        let rows: [ReviewArchiveRow] = try decode(Self.archive)
        #expect(rows.map(\.weekNumber) == [50, 49, 48])
        #expect(rows.map(\.status) == [.upcoming, .open, .sent])
        #expect(rows[0].status.isEditable && rows[1].status.isEditable && !rows[2].status.isEditable)
        let sent = rows[2]
        #expect(sent.hasReport)
        #expect(sent.rating == 4)
        #expect(sent.completion == 0.796)
        #expect(sent.tags == ["deadlines", "social week"])
        #expect(sent.reportHeadline?.isEmpty == false)
        #expect(sent.reportSentAt != nil)
        #expect(!sent.hasReflection && !sent.finalized)
        #expect(rows[1].intentNext == "Gym before class on Tuesday")
        #expect(ReviewFormat.statusLabel(rows[0]) == "Opens Sunday 20:00")
        #expect(ReviewFormat.statusLabel(sent) == nil)
    }

    @Test func `decodes the check-in form`() throws {
        let checkin: ReviewCheckin = try decode(Self.checkin)
        #expect(checkin.weekStart == Day("2026-11-30") && checkin.weekEnd == Day("2026-12-06"))
        #expect(checkin.rangeLabel == "30 Nov to 6 Dec 2026")
        #expect(checkin.status == .open)
        #expect(checkin.checkin.rating == 3)
        #expect(checkin.checkin.intentKept == "partly")
        #expect(checkin.checkin.tags == ["exams"])
        #expect(checkin.lastIntent == "Gym before class on Tuesday")
        #expect(checkin.overview.asked == 3)
        #expect(checkin.reasons.blockers.first == ReviewReason(code: "busy_study", label: "Busy with study"))
        #expect(checkin.tagSuggestions.prefix(2) == ["exams", "deadlines"])

        let gym = try #require(checkin.habits.first { $0.tracker.name == "Gym" })
        #expect(gym.days.count == 7)
        #expect(gym.days.map(\.state) == [.done, .done, .missed, .done, .skipped, .off, .done])
        #expect(gym.summary == "Done Mon, Tue, Thu and Sun, missed Wed, skipped Fri")
        #expect(gym.average == 1.0)
        #expect(gym.flags.first?.kind == .slipped)
        #expect(gym.flags.contains { $0.kind == .wentWell })
        #expect(gym.notes.first?.note == "travel")
        #expect(gym.answer?.blockers == ["busy_study"])
        #expect(gym.answer?.note == "Exam week")

        let run = try #require(checkin.habits.first { $0.tracker.name == "Run" })
        #expect(run.tracker.type == .weeklyCount)
        #expect(run.done == 3 && run.due == 3)
        #expect(run.answer == nil)
    }

    @Test func `the draft starts from what was saved`() throws {
        let checkin: ReviewCheckin = try decode(Self.checkin)
        let draft = ReviewCheckinDraft(checkin.checkin)
        #expect(draft.rating == 3 && draft.energy == nil)
        #expect(draft.weekNote == "" && draft.intentNext == "Gym before class on Tuesday")
        let answer = ReviewAnswerDraft(try #require(checkin.habits.first?.answer))
        #expect(!answer.isEmpty)
        #expect(ReviewAnswerDraft().isEmpty)
    }

    @Test func `the save body sends every field, nulls included`() throws {
        var draft = ReviewCheckinDraft()
        draft.rating = 4
        draft.tags = ["exams"]
        draft.weekNote = "Busy"
        let body = ReviewCheckinBody(
            draft: draft,
            habits: [.init(trackerId: "t1", blockers: ["social"], helpers: [], note: "")],
            submit: true
        )
        let json = try #require(try JSONSerialization.jsonObject(with: API.makeEncoder().encode(body)) as? [String: Any])
        #expect(json["rating"] as? Int == 4)
        #expect(json["energy"] is NSNull)
        #expect(json["intent_kept"] is NSNull)
        #expect(json["week_note"] as? String == "Busy")
        #expect(json["weekend_note"] as? String == "")
        #expect(json["submit"] as? Bool == true)
        let habit = try #require((json["habits"] as? [[String: Any]])?.first)
        #expect(habit["tracker_id"] as? String == "t1")
        #expect(habit["blockers"] as? [String] == ["social"])
    }

    @Test func `decodes a habit's reasons`() throws {
        let reasons: HabitReasons = try decode(Self.reasons)
        #expect(reasons.asked)
        #expect(reasons.counts.all.weeksAnswered == 2)
        #expect(reasons.counts.all.blockers.map(\.code) == ["busy_study", "slept_badly", "social"])
        #expect(reasons.counts.all.since == Day("2026-11-23"))
        #expect(reasons.counts.recent.since == Day("2026-09-07"))
        #expect(reasons.weeks.map(\.weekNumber) == [48, 49, 50])
        #expect(reasons.weeks.last?.current == true)
        #expect(reasons.weeks.last?.rate == nil)
        let w48 = reasons.weeks[0]
        #expect(w48.rate == 1 && w48.rating == 4 && w48.checkedIn && w48.hasReport)
        #expect(w48.blockers.map(\.label) == ["Social plans", "Slept badly"])
        #expect(w48.hasAnswer)
        #expect(!reasons.weeks[2].hasAnswer)
        #expect(reasons.answers.map(\.weekNumber) == [49, 48])
    }

    @Test func `formats the archive labels`() {
        #expect(ReviewFormat.reportFilename(Day("2026-11-30")!) == "Pozzy-weekly-report-2026-W49.pdf")
        #expect(ReviewFormat.reportFilename(Day("2026-12-28")!) == "Pozzy-weekly-report-2026-W53.pdf")
        #expect(ReviewFormat.reportFilename(Day("2027-01-04")!) == "Pozzy-weekly-report-2027-W01.pdf")
        #expect(ReviewFormat.stars(3) == "★★★☆☆")
        #expect(ReviewFormat.stars(nil) == nil)
        #expect(ReviewFormat.percent(0.796) == "80%")
        let week = Day("2026-11-30")!
        let monday8 = ReviewFormat.reportTime(for: week)
        #expect(Day(monday8) == Day("2026-12-07"))
        #expect(ReviewFormat.reportPromise(for: week, now: monday8.addingTimeInterval(-60)) == "Your report arrives Monday at 08:00.")
        #expect(ReviewFormat.reportPromise(for: week, now: monday8.addingTimeInterval(60)) == "Your report goes out within 15 minutes.")
    }
}
